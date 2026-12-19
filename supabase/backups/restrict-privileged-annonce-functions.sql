REVOKE EXECUTE ON FUNCTION public.lower_annonce_price(bigint,bigint), public.renew_annonce(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lower_annonce_price(bigint,bigint), public.renew_annonce(bigint) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.koteka_update_conversation_timestamp() FROM PUBLIC, anon, authenticated;
