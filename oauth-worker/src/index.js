export default {
  async fetch(request, env) {
    if (request.method !== "POST") {
      return new Response("Method Not Allowed", { status: 405 });
    }

    let body;
    try {
      body = await request.json();
    } catch {
      return Response.json({ error: "invalid_json" }, { status: 400 });
    }

    const { code, code_verifier, redirect_uri } = body ?? {};
    if (!code || !code_verifier || redirect_uri !== "paladares://oauth/github") {
      return Response.json({ error: "invalid_request" }, { status: 400 });
    }

    const ghResponse = await fetch("https://github.com/login/oauth/access_token", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify({
        client_id: env.GITHUB_CLIENT_ID,
        client_secret: env.GITHUB_CLIENT_SECRET,
        code,
        code_verifier,
        redirect_uri,
      }),
    });

    const data = await ghResponse.json();
    if (!ghResponse.ok || !data.access_token) {
      return Response.json({ error: "token_exchange_failed" }, { status: 502 });
    }

    return Response.json({
      access_token: data.access_token,
      token_type: data.token_type ?? "bearer",
      scope: data.scope ?? "",
    });
  },
};
