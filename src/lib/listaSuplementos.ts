// Lista de suplementos: o Fabricio edita no painel (Biblioteca > Suplementos). Aqui só lê.
// Chave pública (a mesma que o app do aluno usa no navegador): só alcança a lista já pronta, sem gravar nada.
const URL_LISTA = 'https://qhzifnyjyxdushxorzrk.supabase.co/rest/v1/rpc/suplementos_indicados_publico';
const CHAVE = 'sb_publishable_qph0mJ7a0tVoMhXs6yF6ZQ_k8HgA2FR';
const DONO = 'a9798432-60bd-4ac8-a035-d139a47ad59b';

export interface CompactItem { id: string; name: string; link: string; note?: string | null }

export async function carregaListaSuplementos(): Promise<CompactItem[]> {
  const r = await fetch(URL_LISTA, {
    method: 'POST',
    headers: { apikey: CHAVE, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_owner: DONO }),
  });
  if (!r.ok) throw new Error(`Lista de suplementos: ${r.status}`);
  const l = (await r.json()) as { id: string; nome: string; observacao: string | null; link: string }[];
  return l.filter((x) => /^https?:\/\//i.test(x.link)).map((x) => ({ id: x.id, name: x.nome, link: x.link, note: x.observacao }));
}
