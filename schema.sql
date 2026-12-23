create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null,
  role text not null default 'pembaca' check (role in ('pembaca','editor','admin'))
);
create table public.posts (
  id bigint generated always as identity primary key,
  author_id uuid default auth.uid() references auth.users on delete set null,
  author text not null default 'Warga',
  type text not null default 'opini' check (type in ('berita','opini')),
  category text not null check (category in ('Nasional','Ekonomi','Teknologi','Opini','Gaya Hidup')),
  status text not null default 'Menunggu Review' check (status in ('Terbit','Draf','Menunggu Review')),
  title text not null check (char_length(title) <= 200),
  excerpt text check (char_length(excerpt) <= 500),
  content text check (char_length(content) <= 20000),
  created_at timestamptz not null default now()
);

create function public.is_staff() returns boolean language sql stable security definer set search_path = '' as
$$ select exists(select 1 from public.profiles where id = auth.uid() and role in ('admin','editor')) $$;

create function public.new_user() returns trigger language plpgsql security definer set search_path = '' as
$$ begin insert into public.profiles(id, name) values (new.id, split_part(new.email,'@',1)); return new; end $$;
create trigger on_signup after insert on auth.users for each row execute function public.new_user();

-- nama penulis warga diisi server, supaya tidak bisa mengaku "Redaksi"
create function public.set_author() returns trigger language plpgsql security definer set search_path = '' as
$$ begin
  if not public.is_staff() then
    new.author_id := auth.uid();
    new.author := coalesce((select name from public.profiles where id = auth.uid()), 'Warga') || ' (warga)';
    new.created_at := now();
  end if;
  return new;
end $$;
create trigger before_post before insert on public.posts for each row execute function public.set_author();

alter table public.profiles enable row level security;
alter table public.posts enable row level security;

create policy "profil sendiri" on public.profiles for select using (id = auth.uid());
create policy "baca" on public.posts for select using (status = 'Terbit' or public.is_staff());
create policy "kirim" on public.posts for insert to authenticated
  with check (public.is_staff() or (author_id = auth.uid() and type = 'opini' and status = 'Menunggu Review'));
create policy "ubah" on public.posts for update to authenticated using (public.is_staff()) with check (public.is_staff());
create policy "hapus" on public.posts for delete to authenticated using (public.is_staff());

grant select on public.posts to anon, authenticated;
grant insert, update, delete on public.posts to authenticated;
grant select on public.profiles to authenticated;
