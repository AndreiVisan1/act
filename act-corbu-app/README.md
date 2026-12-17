# Act Corbu – aplicația web

Site cu conturi (nume de utilizator, parolă, cod de invitație), profil cu aptitudini și contribuția dorită, calendarul 2027 și pagina de evenimente. Se poate pune pe ecranul telefonului ca o aplicație.

Dacă deschizi `index.html` fără `config.js`, aplicația pornește în **mod demonstrativ**: datele stau doar în browserul tău. Intri cu `echipa` / `demo1234` sau îți faci cont cu codul `CORBU2027`.

## Ce e în folder

| Fișier | La ce folosește |
|---|---|
| `index.html` | Toată aplicația |
| `config.example.js` | Model pentru `config.js`, cu datele de conectare la Supabase |
| `supabase/schema.sql` | Baza de date și regulile de acces |
| `manifest.webmanifest`, `sw.js`, `icons/` | Ca aplicația să se poată instala pe telefon |

## Punerea online (cam 30 de minute, o singură dată)

### 1. Baza de date (Supabase, gratuit)
1. Fă-ți cont pe [supabase.com](https://supabase.com) și creează un proiect nou. La regiune alege **Frankfurt (eu-central-1)**, ca datele să rămână în UE.
2. Mergi la **SQL Editor → New query**, lipește tot conținutul din `supabase/schema.sql` și apasă **Run**.
3. Mergi la **Authentication → Sign In / Providers → Email** și **oprește „Confirm email”**. Conturile folosesc nume de utilizator, nu adrese reale, așa că nu se trimit e-mailuri.
4. Mergi la **Project Settings → API** și copiază **Project URL** și cheia **anon public**.
5. Copiază `config.example.js` ca `config.js` și pune acolo cele două valori. Cheia „anon” poate fi publică: datele sunt protejate de regulile din `schema.sql`.
6. Schimbă codul de invitație de probă: **Table Editor → invite_codes**. Șterge `CORBU2027` sau oprește-l (coloana `active`) și adaugă codul vostru. După ce devii administrator, poți gestiona codurile și din pagina **Membri**.

7. Rulează la fel și `supabase/migration-2-inscrieri.sql` (înscrieri fără cont, ora atelierelor, prezență).

### 2. Site-ul (GitHub Pages, gratuit)
1. Creează un repository nou pe GitHub, de exemplu `act-corbu`. Pentru GitHub Pages gratuit, repository-ul trebuie să fie public. Codul nu conține parole sau date personale.
2. Încarcă toate fișierele din acest folder, inclusiv `config.js`.
3. **Settings → Pages → Build and deployment**: Source „Deploy from a branch”, branch `main`, folder `/ (root)`. Salvează.
4. În 1–2 minute site-ul e la `https://NUME-UTILIZATOR.github.io/act-corbu/`.
5. În Supabase, la **Authentication → URL Configuration**, pune adresa asta ca **Site URL**.

### 3. Primul administrator
Înregistrează-te pe site cu codul de invitație, apoi rulează în Supabase (**SQL Editor**):

```sql
update public.profiles set role = 'admin' where username = 'numele-tau';
```

De aici încolo, din pagina **Membri** poți adăuga și alți oameni în echipă.

## Pe telefon
- **Android (Chrome):** deschide site-ul, apoi meniul cu trei puncte → „Adaugă pe ecranul de pornire” (sau butonul „Instalează aplicația” din Profil).
- **iPhone (Safari):** butonul Partajează → „Adaugă pe ecranul principal”.

## Cine ce poate face
- **Oricine are cod de invitație** își face cont (doar persoane de peste 16 ani).
- **Membrii** își iau zile libere din calendar, aleg un eveniment aprobat, scriu o notă, propun evenimente și își editează propunerile până sunt aprobate.
- **Echipa** (administratorii) aprobă sau respinge evenimente, atribuie orice zi oricui, schimbă audiențele, gestionează codurile de invitație și rolurile.
- Fiecare își poate șterge singur contul din pagina **Profil**.

## Bine de știut
- **Parola uitată.** Nu există e-mail de resetare, pentru că nu folosim adrese reale. Un administrator setează o parolă nouă din **SQL Editor**:
  ```sql
  update auth.users set encrypted_password = extensions.crypt('ParolaNoua123', extensions.gen_salt('bf'))
  where email = 'numele-utilizatorului@membri.actcorbu.ro';
  ```
  Spune-i omului parola nouă și roagă-l să intre în cont cu ea.
- **Proiectele gratuite Supabase se pun pe pauză după o săptămână fără activitate.** Dacă site-ul nu se încarcă după o pauză lungă, intră în Supabase și apasă „Restore project”. Cât timp e folosit săptămânal, nu se întâmplă.
- **Domeniul din `config.js` (`emailDomain`)** nu se mai schimbă după ce există conturi, altfel nu se mai poate intra în ele.
- **Actualizări.** Când schimbi `index.html`, mărește numărul din `sw.js` (`actcorbu-v1` → `actcorbu-v2`), ca telefoanele să ia versiunea nouă.
