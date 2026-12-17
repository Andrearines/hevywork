-- Migración 023: Tabla user_consents para consentimientos legales
-- Versión: 20261208000000
-- Spec: 023 v2.3.0 - T-LEGAL-01

CREATE TABLE IF NOT EXISTS public.user_consents (
  id BIGSERIAL PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  consent_id TEXT NOT NULL CHECK (consent_id IN ('C-01','C-02','C-03','C-04','C-05','C-06','C-07','C-08','C-09','C-10')),
  granted BOOLEAN NOT NULL DEFAULT FALSE,
  granted_at TIMESTAMPTZ,
  revoked_at TIMESTAMPTZ,
  version TEXT NOT NULL CHECK (length(trim(version)) > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, consent_id)
);

ALTER TABLE public.user_consents ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users manage own consents" ON public.user_consents
  FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Trigger updated_at
CREATE TRIGGER set_updated_at_user_consents
  BEFORE UPDATE ON public.user_consents
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Índice para consultas por consent_id
CREATE INDEX IF NOT EXISTS idx_user_consents_consent_id ON public.user_consents (consent_id);

-- Grants mínimos
REVOKE ALL ON TABLE public.user_consents FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.user_consents TO authenticated;