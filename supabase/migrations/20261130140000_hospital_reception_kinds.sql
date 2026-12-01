-- Tipos de recepción de hospital más comunes.
--
-- Antes solo había 'urgencias' y 'consulta_regular' (que la app ahora muestra
-- como «Consulta general»). Se agregan especialidades frecuentes para que el
-- administrador clasifique cada hospital. Las etiquetas en español viven en
-- lib/shared/domain/hospital_reception_kind.dart.

alter type public.hospital_reception_kind add value if not exists 'especialidades';
alter type public.hospital_reception_kind add value if not exists 'pediatria';
alter type public.hospital_reception_kind add value if not exists 'ginecobstetricia';
alter type public.hospital_reception_kind add value if not exists 'traumatologia';
alter type public.hospital_reception_kind add value if not exists 'cardiologia';
alter type public.hospital_reception_kind add value if not exists 'quemados';
alter type public.hospital_reception_kind add value if not exists 'psiquiatria';
