
import { createClient } from "npm:@supabase/supabase-js@2";

const DEVICE_ID = "home_01";

const OWNER_USER_ID =
  "efc6a394-b6f9-4bf9-bd7e-e0f01807d2a0";

Deno.serve(async (req: Request) => {
  if (req.method !== "GET") {
    return Response.json(
      { error: "Method not allowed" },
      { status: 405 }
    );
  }

  // 1. Verify ESP32 device secret
  const deviceSecret = Deno.env.get("DEVICE_SECRET");
  const receivedSecret = req.headers.get("x-device-secret");

  if (!deviceSecret || receivedSecret !== deviceSecret) {
    return Response.json(
      { error: "Unauthorized device" },
      { status: 401 }
    );
  }

  // 2. Connect to Supabase
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !serviceRoleKey) {
    return Response.json(
      { error: "Supabase environment configuration missing" },
      { status: 500 }
    );
  }

  const supabase = createClient(
    supabaseUrl,
    serviceRoleKey
  );

  // 3. Fetch only the owner's four relay records
  const { data, error } = await supabase
    .from("relay_states")
    .select("relay_number, relay_name, is_on")
    .eq("device_id", DEVICE_ID)
    .eq("user_id", OWNER_USER_ID)
    .order("relay_number");

  if (error) {
    console.error("Database error:", error.message);

    return Response.json(
      { error: "Failed to fetch relay states" },
      { status: 500 }
    );
  }

  // 4. Validate relay records
  if (!data || data.length !== 4) {
    return Response.json(
      {
        error: "Expected exactly four relay records",
        received: data?.length ?? 0
      },
      { status: 500 }
    );
  }

  return Response.json({
    device_id: DEVICE_ID,
    relays: data,
  });
});
