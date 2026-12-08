-- A third kind of account: professionals who offer services to creators
-- and brands (talent managers, editors, photographers, models...).
-- New enum values can't be used in the migration that adds them, so the
-- tables that use them follow in 20261211000100_services_network.sql.

alter type public.user_role add value if not exists 'professional';
alter type public.report_target add value if not exists 'direct_message';
