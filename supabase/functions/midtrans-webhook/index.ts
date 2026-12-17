import { withSupabase } from "npm:@supabase/server";
import { handleMidtransWebhook } from "./handler.ts";

Deno.serve(
  withSupabase({ auth: "none" }, (request, ctx) =>
    handleMidtransWebhook(request, {
      getEnv: (name) => Deno.env.get(name),
      // Use Supabase's preconfigured admin client so modern secret keys are sent
      // using the platform's supported transport rather than as a legacy JWT.
      createAdmin: (_url, _serviceKey) => ctx.supabaseAdmin,
    })
  )
);
