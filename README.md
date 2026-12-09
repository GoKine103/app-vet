# AlmaVet

App para atención veterinaria a domicilio: agenda, fichas de pacientes, vacunas, recetas en PDF y portal para tutores.

- Se usa en el navegador del celular o del computador y se puede instalar en la pantalla de inicio.
- Dirección: https://gokine103.github.io/app-vet/
- Respaldo online y portal de tutores con Supabase: completa `SUPA_URL` y `SUPA_KEY` (key publicable) al inicio del script de `index.html` y ejecuta `supabase.sql` una vez en el SQL Editor del proyecto.
- El tutor abre su enlace (`?t=...`) sin crear cuenta y ve solo lo marcado como visible: comentarios, indicaciones, vacunas, recetas y próximos controles.
- Sin Supabase, los datos quedan en el dispositivo; usa Perfil > Respaldo en archivo.
- Las notas de audio se guardan en el dispositivo (IndexedDB) y, con sesión iniciada, en el bucket privado `audios`.
