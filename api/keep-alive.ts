import { createClient } from '@supabase/supabase-js';
import { handleSchedule } from '@vercel/schedules';

export const POST = handleSchedule(async (metadata) => {
  const supabaseUrl = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

  if (!supabaseUrl || !serviceRoleKey) {
    throw new Error(
      'Variáveis ausentes no ambiente Vercel: defina SUPABASE_URL (ou VITE_SUPABASE_URL) e SUPABASE_SERVICE_ROLE_KEY.'
    );
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
  });

  const { data: cicloData, error: rpcError } = await supabase.rpc('executar_ciclo_keepalive');
  if (rpcError) {
    throw new Error(`Falha ao executar RPC executar_ciclo_keepalive: ${rpcError.message}`);
  }

  const { count, error: countError } = await supabase
    .from('dados_temp')
    .select('id', { count: 'exact', head: true });

  if (countError) {
    throw new Error(`Falha ao consultar public.dados_temp: ${countError.message}`);
  }

  console.log('[keep-alive] Execução concluída', {
    schedule: metadata.name,
    executionId: metadata.executionId,
    scheduledAt: metadata.scheduledAt.toISOString(),
    ciclo: cicloData,
    totalRegistrosAtuais: count ?? 0,
  });
});
