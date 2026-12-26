# Painel da Área de Membros: agora é login de verdade

- Entra com **e-mail e senha** de uma conta do Supabase (Authentication > Users).
- Quem pode gravar é decidido no banco (`public.area_admins` + policies), não na tela.
- SQL: `supabase/migrations/20261226120000_trava_escrita_area_membros.sql`.
- Os SQLs antigos da raiz (`CONFIGURAR-*`, `CRIAR-TABELA-*`) criavam policies abertas pra qualquer visitante. **Não rodar de novo.**
