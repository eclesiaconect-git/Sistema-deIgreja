-- ============================================================
-- SISTEMA DA IGREJA — SCHEMA COMPLETO (Supabase novo)
--
-- Substitui schema.sql + todas as migration_*.sql.
-- Inclui o que existia só no Supabase antigo (banners, galeria,
-- oracoes_catalogo, publicacoes, buckets de imagens) e as colunas
-- que o código usa (logo_url, capa_url, transmissao_url, etc.).
--
-- COMO USAR: Supabase novo -> SQL Editor -> New query -> cole tudo -> Run.
-- É seguro rodar mais de uma vez.
-- ============================================================


-- ------------------------------------------------------------
-- 1. TABELAS
-- ------------------------------------------------------------

-- Perfis (ligado ao login do Supabase Auth)
create table if not exists public.perfis (
  id uuid primary key references auth.users(id) on delete cascade,
  nome text not null,
  email text,
  papel text not null default 'lider' check (papel in ('admin', 'tesouraria', 'lider')),
  created_at timestamptz default now()
);

create table if not exists public.membros (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  telefone text,
  email text,
  ministerio text,
  data_nascimento date,
  ativo boolean default true,
  created_at timestamptz default now()
);

create table if not exists public.dizimos (
  id uuid primary key default gen_random_uuid(),
  membro_id uuid references public.membros(id) on delete set null,
  nome_avulso text,
  data_nascimento_avulso date,
  valor numeric(10,2) not null,
  tipo text not null default 'dizimo' check (tipo in ('dizimo', 'oferta', 'outro')),
  data_recebimento date not null default current_date,
  observacao text,
  created_at timestamptz default now()
);

create table if not exists public.escalas (
  id uuid primary key default gen_random_uuid(),
  evento text not null,
  data_evento date not null,
  hora text,
  created_at timestamptz default now()
);

create table if not exists public.escala_membros (
  id uuid primary key default gen_random_uuid(),
  escala_id uuid references public.escalas(id) on delete cascade,
  membro_id uuid references public.membros(id) on delete cascade,
  funcao text
);

create table if not exists public.atividades (
  id uuid primary key default gen_random_uuid(),
  titulo text not null,
  descricao text,
  data_evento date,
  hora text,
  recorrente boolean default false,
  dia_semana int,
  local text,
  created_at timestamptz default now()
);

create table if not exists public.pedidos_oracao (
  id uuid primary key default gen_random_uuid(),
  nome text,
  contato text,
  pedido text not null,
  mostrar_nome boolean default true,
  atendido boolean default false,
  created_at timestamptz default now()
);

create table if not exists public.configuracoes (
  id int primary key default 1,
  nome_igreja text not null default 'Nome da Igreja',
  pix_chave text,
  pix_tipo text default 'email',
  pix_nome_recebedor text,
  pix_cidade text default 'BRASIL',
  sobre_texto text,
  nome_paroco text,
  logo_url text,
  capa_url text,
  instagram text,
  facebook text,
  whatsapp text,
  transmissao_url text,
  limite_intencoes_missa int default 10,
  updated_at timestamptz default now(),
  constraint somente_uma_linha check (id = 1)
);

create table if not exists public.intencoes_missa (
  id uuid primary key default gen_random_uuid(),
  nome text,
  contato text,
  intencao text not null,
  titulo_missa text,
  data_missa date not null,
  hora_missa text,
  atendida boolean default false,
  created_at timestamptz default now()
);

create table if not exists public.banners (
  id uuid primary key default gen_random_uuid(),
  imagem_url text not null,
  titulo text,
  link text,
  ordem int default 0,
  ativo boolean default true,
  created_at timestamptz default now()
);

create table if not exists public.galeria (
  id uuid primary key default gen_random_uuid(),
  imagem_url text not null,
  legenda text,
  data_evento date,
  created_at timestamptz default now()
);

create table if not exists public.oracoes_catalogo (
  id uuid primary key default gen_random_uuid(),
  categoria text not null,
  titulo text not null,
  texto text not null,
  ordem int default 0,
  created_at timestamptz default now()
);

create table if not exists public.publicacoes (
  id uuid primary key default gen_random_uuid(),
  titulo text,
  texto text,
  fixado boolean default false,
  created_at timestamptz default now()
);

-- Colunas que podem faltar se as tabelas já existiam (projeto parcialmente configurado)
alter table public.perfis        add column if not exists email text;
alter table public.dizimos       add column if not exists data_nascimento_avulso date;
alter table public.configuracoes add column if not exists sobre_texto text;
alter table public.configuracoes add column if not exists nome_paroco text;
alter table public.configuracoes add column if not exists logo_url text;
alter table public.configuracoes add column if not exists capa_url text;
alter table public.configuracoes add column if not exists instagram text;
alter table public.configuracoes add column if not exists facebook text;
alter table public.configuracoes add column if not exists whatsapp text;
alter table public.configuracoes add column if not exists transmissao_url text;
alter table public.configuracoes add column if not exists limite_intencoes_missa int default 10;

-- Preenche o e-mail de perfis que já existiam
update public.perfis p set email = u.email
from auth.users u
where p.id = u.id and p.email is null;

-- Linha única de configurações
insert into public.configuracoes (id, nome_igreja, pix_cidade)
values (1, 'Nome da Igreja', 'BRASIL')
on conflict (id) do nothing;


-- ------------------------------------------------------------
-- 2. FUNÇÕES E GATILHOS
-- ------------------------------------------------------------

-- Cria o perfil automaticamente quando um usuário é criado no Auth
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.perfis (id, nome, email, papel)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'nome', new.email),
    new.email,
    coalesce(new.raw_user_meta_data->>'papel', 'lider')
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Conta intenções de missa por data+horário sem expor a tabela inteira
create or replace function public.contar_intencoes_missa(p_data date, p_hora text)
returns int
language sql
security definer
set search_path = public
as $$
  select count(*)::int
  from public.intencoes_missa
  where data_missa = p_data
    and coalesce(hora_missa, '') = coalesce(p_hora, '');
$$;

grant execute on function public.contar_intencoes_missa(date, text) to anon, authenticated;


-- ------------------------------------------------------------
-- 3. SEGURANÇA (Row Level Security)
-- ------------------------------------------------------------

alter table public.perfis            enable row level security;
alter table public.membros           enable row level security;
alter table public.dizimos           enable row level security;
alter table public.escalas           enable row level security;
alter table public.escala_membros    enable row level security;
alter table public.atividades        enable row level security;
alter table public.pedidos_oracao    enable row level security;
alter table public.configuracoes     enable row level security;
alter table public.intencoes_missa   enable row level security;
alter table public.banners           enable row level security;
alter table public.galeria           enable row level security;
alter table public.oracoes_catalogo  enable row level security;
alter table public.publicacoes       enable row level security;

-- PERFIS
drop policy if exists "usuarios logados veem perfis" on public.perfis;
create policy "usuarios logados veem perfis" on public.perfis
  for select using (auth.role() = 'authenticated');

drop policy if exists "admin atualiza perfis" on public.perfis;
create policy "admin atualiza perfis" on public.perfis
  for update using (
    exists (select 1 from public.perfis p where p.id = auth.uid() and p.papel = 'admin')
  );

-- Somente equipe logada: membros, dízimos, escalas
drop policy if exists "equipe logada gerencia membros" on public.membros;
create policy "equipe logada gerencia membros" on public.membros
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

drop policy if exists "equipe logada gerencia dizimos" on public.dizimos;
create policy "equipe logada gerencia dizimos" on public.dizimos
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

drop policy if exists "equipe logada gerencia escalas" on public.escalas;
create policy "equipe logada gerencia escalas" on public.escalas
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

drop policy if exists "equipe logada gerencia escala_membros" on public.escala_membros;
create policy "equipe logada gerencia escala_membros" on public.escala_membros
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

-- ATIVIDADES: público lê, equipe edita
drop policy if exists "qualquer um le atividades" on public.atividades;
create policy "qualquer um le atividades" on public.atividades
  for select using (true);

drop policy if exists "equipe logada edita atividades" on public.atividades;
create policy "equipe logada edita atividades" on public.atividades
  for insert with check (auth.role() = 'authenticated');

drop policy if exists "equipe logada atualiza atividades" on public.atividades;
create policy "equipe logada atualiza atividades" on public.atividades
  for update using (auth.role() = 'authenticated');

drop policy if exists "equipe logada apaga atividades" on public.atividades;
create policy "equipe logada apaga atividades" on public.atividades
  for delete using (auth.role() = 'authenticated');

-- CONFIGURAÇÕES: público lê, equipe atualiza
drop policy if exists "qualquer um le configuracoes" on public.configuracoes;
create policy "qualquer um le configuracoes" on public.configuracoes
  for select using (true);

drop policy if exists "equipe logada atualiza configuracoes" on public.configuracoes;
create policy "equipe logada atualiza configuracoes" on public.configuracoes
  for update using (auth.role() = 'authenticated');

-- BANNERS, GALERIA, PUBLICAÇÕES, ORAÇÕES: público lê, equipe gerencia
drop policy if exists "qualquer um le banners" on public.banners;
create policy "qualquer um le banners" on public.banners
  for select using (true);
drop policy if exists "equipe logada gerencia banners" on public.banners;
create policy "equipe logada gerencia banners" on public.banners
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

drop policy if exists "qualquer um le galeria" on public.galeria;
create policy "qualquer um le galeria" on public.galeria
  for select using (true);
drop policy if exists "equipe logada gerencia galeria" on public.galeria;
create policy "equipe logada gerencia galeria" on public.galeria
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

drop policy if exists "qualquer um le publicacoes" on public.publicacoes;
create policy "qualquer um le publicacoes" on public.publicacoes
  for select using (true);
drop policy if exists "equipe logada gerencia publicacoes" on public.publicacoes;
create policy "equipe logada gerencia publicacoes" on public.publicacoes
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

drop policy if exists "qualquer um le oracoes_catalogo" on public.oracoes_catalogo;
create policy "qualquer um le oracoes_catalogo" on public.oracoes_catalogo
  for select using (true);
drop policy if exists "equipe logada gerencia oracoes_catalogo" on public.oracoes_catalogo;
create policy "equipe logada gerencia oracoes_catalogo" on public.oracoes_catalogo
  for all using (auth.role() = 'authenticated') with check (auth.role() = 'authenticated');

-- PEDIDOS DE ORAÇÃO: qualquer um envia, só equipe lê/gerencia
drop policy if exists "qualquer um envia pedido de oracao" on public.pedidos_oracao;
create policy "qualquer um envia pedido de oracao" on public.pedidos_oracao
  for insert with check (true);
drop policy if exists "equipe logada le pedidos" on public.pedidos_oracao;
create policy "equipe logada le pedidos" on public.pedidos_oracao
  for select using (auth.role() = 'authenticated');
drop policy if exists "equipe logada atualiza pedidos" on public.pedidos_oracao;
create policy "equipe logada atualiza pedidos" on public.pedidos_oracao
  for update using (auth.role() = 'authenticated');
drop policy if exists "equipe logada apaga pedidos" on public.pedidos_oracao;
create policy "equipe logada apaga pedidos" on public.pedidos_oracao
  for delete using (auth.role() = 'authenticated');

-- INTENÇÕES DE MISSA: qualquer um envia, só equipe lê/gerencia
drop policy if exists "qualquer um envia intencao de missa" on public.intencoes_missa;
create policy "qualquer um envia intencao de missa" on public.intencoes_missa
  for insert with check (true);
drop policy if exists "equipe logada le intencoes de missa" on public.intencoes_missa;
create policy "equipe logada le intencoes de missa" on public.intencoes_missa
  for select using (auth.role() = 'authenticated');
drop policy if exists "equipe logada atualiza intencoes de missa" on public.intencoes_missa;
create policy "equipe logada atualiza intencoes de missa" on public.intencoes_missa
  for update using (auth.role() = 'authenticated');
drop policy if exists "equipe logada apaga intencoes de missa" on public.intencoes_missa;
create policy "equipe logada apaga intencoes de missa" on public.intencoes_missa
  for delete using (auth.role() = 'authenticated');


-- ------------------------------------------------------------
-- 4. STORAGE (buckets de imagens, públicos para leitura)
-- ------------------------------------------------------------

insert into storage.buckets (id, name, public)
values
  ('banners', 'banners', true),
  ('galeria', 'galeria', true),
  ('logo',    'logo',    true),
  ('capa',    'capa',    true)
on conflict (id) do update set public = true;

drop policy if exists "imagens publicas leitura" on storage.objects;
create policy "imagens publicas leitura" on storage.objects
  for select using (bucket_id in ('banners', 'galeria', 'logo', 'capa'));

drop policy if exists "equipe envia imagens" on storage.objects;
create policy "equipe envia imagens" on storage.objects
  for insert with check (
    bucket_id in ('banners', 'galeria', 'logo', 'capa') and auth.role() = 'authenticated'
  );

drop policy if exists "equipe atualiza imagens" on storage.objects;
create policy "equipe atualiza imagens" on storage.objects
  for update using (
    bucket_id in ('banners', 'galeria', 'logo', 'capa') and auth.role() = 'authenticated'
  );

drop policy if exists "equipe remove imagens" on storage.objects;
create policy "equipe remove imagens" on storage.objects
  for delete using (
    bucket_id in ('banners', 'galeria', 'logo', 'capa') and auth.role() = 'authenticated'
  );


-- ============================================================
-- 5. DEPOIS DE RODAR ESTE ARQUIVO
--
-- a) Em Authentication -> Users -> Add user, crie seu usuário
--    (marque "Auto Confirm User").
-- b) Rode a linha abaixo, trocando pelo seu e-mail, para torná-lo admin
--    (sem isso o usuário entra como "lider" e não vê a tela Usuários):
--
--    update public.perfis set papel = 'admin' where email = 'SEU-EMAIL@exemplo.com';
-- ============================================================
