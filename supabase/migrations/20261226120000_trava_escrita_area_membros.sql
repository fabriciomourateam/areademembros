-- Área de Membros: só o dono grava. Todo mundo continua lendo.
-- Antes: as policies liberavam INSERT/UPDATE/DELETE pra qualquer visitante, e a senha do painel só escondia o botão.
-- Depois: quem grava precisa estar logado (Supabase Auth) E estar em public.area_admins.
-- Pode rodar de novo sem problema. ANTES de rodar: criar o usuário do dono em Authentication > Users > Add user,
-- e no fim do arquivo pôr o e-mail dele no INSERT.

BEGIN;

-- 1) Quem pode gravar
CREATE TABLE IF NOT EXISTS public.area_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  criado_em timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.area_admins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.area_admins FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.eh_dono() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$ SELECT EXISTS (SELECT 1 FROM public.area_admins a WHERE a.user_id = (SELECT auth.uid())) $$;
REVOKE ALL ON FUNCTION public.eh_dono() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.eh_dono() TO anon, authenticated;

-- 2) Tabelas da página: apaga TODAS as policies antigas (os nomes podem ter mudado no painel) e cria só as certas
DO $$
DECLARE t text; p record;
BEGIN
  FOREACH t IN ARRAY ARRAY['supplements_compact', 'supplements_photos', 'app_settings', 'mentorship_config'] LOOP
    IF to_regclass('public.' || t) IS NULL THEN CONTINUE; END IF;
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    FOR p IN SELECT policyname FROM pg_policies WHERE schemaname = 'public' AND tablename = t LOOP
      EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, t);
    END LOOP;
    EXECUTE format('CREATE POLICY "todos leem" ON public.%I FOR SELECT USING (true)', t);
    EXECUTE format('CREATE POLICY "dono insere" ON public.%I FOR INSERT TO authenticated WITH CHECK ((SELECT public.eh_dono()))', t);
    EXECUTE format('CREATE POLICY "dono altera" ON public.%I FOR UPDATE TO authenticated USING ((SELECT public.eh_dono())) WITH CHECK ((SELECT public.eh_dono()))', t);
    EXECUTE format('CREATE POLICY "dono apaga" ON public.%I FOR DELETE TO authenticated USING ((SELECT public.eh_dono()))', t);
    EXECUTE format('REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.%I FROM anon', t);
    EXECUTE format('GRANT SELECT ON public.%I TO anon, authenticated', t);
    EXECUTE format('GRANT INSERT, UPDATE, DELETE ON public.%I TO authenticated', t);
  END LOOP;

  -- Tabela antiga de senhas em texto puro (o site não usa): ninguém lê nem grava pela internet. Nada é apagado.
  IF to_regclass('public.app_passwords') IS NOT NULL THEN
    ALTER TABLE public.app_passwords ENABLE ROW LEVEL SECURITY;
    FOR p IN SELECT policyname FROM pg_policies WHERE schemaname = 'public' AND tablename = 'app_passwords' LOOP
      EXECUTE format('DROP POLICY %I ON public.app_passwords', p.policyname);
    END LOOP;
    REVOKE ALL ON public.app_passwords FROM anon, authenticated;
  END IF;

  -- 3) Fotos (bucket "supplements"): só as policies que falam deste bucket
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname = 'storage' AND tablename = 'objects'
             AND (coalesce(qual, '') || coalesce(with_check, '')) LIKE '%''supplements''%' LOOP
    EXECUTE format('DROP POLICY %I ON storage.objects', p.policyname);
  END LOOP;
END $$;

CREATE POLICY "supplements: todos leem" ON storage.objects FOR SELECT USING (bucket_id = 'supplements');
CREATE POLICY "supplements: dono envia" ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'supplements' AND (SELECT public.eh_dono()));
CREATE POLICY "supplements: dono altera" ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'supplements' AND (SELECT public.eh_dono())) WITH CHECK (bucket_id = 'supplements' AND (SELECT public.eh_dono()));
CREATE POLICY "supplements: dono apaga" ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'supplements' AND (SELECT public.eh_dono()));

-- 4) O dono (trocar pelo e-mail do usuário criado em Authentication; não salvar o e-mail no repositório, que é público)
INSERT INTO public.area_admins (user_id)
SELECT id FROM auth.users WHERE lower(email) = lower('EMAIL_DO_DONO_AQUI')
ON CONFLICT DO NOTHING;

-- Trava de segurança: sem dono cadastrado, desfaz tudo em vez de deixar o painel sem ninguém.
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.area_admins) THEN
    RAISE EXCEPTION 'Nenhum dono cadastrado: crie o usuario em Authentication e ponha o e-mail dele no passo 4';
  END IF;
END $$;

COMMIT;

-- Conferência: nenhuma linha de escrita pode aparecer pra "public" ou "anon"
SELECT schemaname, tablename, policyname, cmd, roles FROM pg_policies
WHERE (schemaname = 'public' AND tablename IN ('supplements_compact', 'supplements_photos', 'app_settings', 'mentorship_config', 'app_passwords'))
   OR (schemaname = 'storage' AND tablename = 'objects')
ORDER BY 1, 2, 4;
