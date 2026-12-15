import { createClient } from "npm:@supabase/supabase-js@2";
import { handleMidtransWebhook } from "./handler.ts";

Deno.serve((request: Request) =>
  handleMidtransWebhook(request, {
    getEnv: (name) => Deno.env.get(name),
    createAdmin: (url, serviceKey) => createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    }),
  })
);
