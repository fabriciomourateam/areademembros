// Login do painel: conta de verdade no Supabase. Quem decide se pode gravar é o banco (função eh_dono + policies),
// não esta tela: ver supabase/migrations/20261226120000_trava_escrita_area_membros.sql
import { useEffect, useState } from 'react';
import { supabase } from './supabase';

async function ehDono(): Promise<boolean> {
  const { data, error } = await supabase.rpc('eh_dono');
  if (error) throw error;
  return data === true;
}

/** Entra com e-mail e senha. Devolve a mensagem de erro, ou null se deu certo. */
export async function entrar(email: string, senha: string): Promise<string | null> {
  const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password: senha });
  if (error) return /invalid/i.test(error.message) ? 'E-mail ou senha incorretos' : 'Não foi possível entrar. Tente de novo.';
  try {
    if (await ehDono()) return null;
    await supabase.auth.signOut({ scope: 'local' });
    return 'Esta conta não pode editar a Área de Membros.';
  } catch (e) {
    console.error('Erro ao conferir o acesso:', e);
    await supabase.auth.signOut({ scope: 'local' });
    return 'Não foi possível conferir o acesso. Tente de novo.';
  }
}
export const sair = () => supabase.auth.signOut({ scope: 'local' });

/** true só com login válido de quem pode editar. */
export function useAdmin(): boolean {
  const [dono, setDono] = useState(false);
  useEffect(() => {
    let vivo = true;
    const confere = (logado: boolean) => {
      if (!logado) { if (vivo) setDono(false); return; }
      ehDono().then((d) => { if (vivo) setDono(d); }).catch(() => { if (vivo) setDono(false); });
    };
    supabase.auth.getSession().then(({ data }) => confere(!!data.session));
    // setTimeout: chamar o Supabase direto dentro deste aviso trava o login (recomendação da biblioteca).
    const { data } = supabase.auth.onAuthStateChange((_e, s) => { setTimeout(() => confere(!!s), 0); });
    return () => { vivo = false; data.subscription.unsubscribe(); };
  }, []);
  return dono;
}

/** Update/delete barrado pelo banco volta sem erro e com zero linhas: aqui isso vira erro, pra tela não dizer "salvo" à toa. */
export function exigeLinha<T>(r: { data: T[] | null; error: unknown }): T[] {
  if (r.error) throw r.error;
  if (!r.data?.length) throw new Error('Nada foi alterado. Entre de novo no painel e tente outra vez.');
  return r.data;
}
