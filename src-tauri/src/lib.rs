
use reqwest::Client;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::sync::Mutex;
use tauri::State;
use altcha::{Challenge, SolveChallengeOptions, solve_challenge};
use base64::{Engine as _, engine::general_purpose::STANDARD};

struct AuthState {
    api_base: Mutex<String>,
    token: Mutex<Option<String>>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct LoginRequest {
    login: String,
    password: String,
    captcha_token: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct MfaRequest {
    ticket: String,
    code: String,
}

#[derive(Serialize)]
struct AuthResponse {
    kind: String,
    message: Option<String>,
    token: Option<String>,
    user: Option<Value>,
    ticket: Option<String>,
    challenge: Option<Value>,
    methods: Option<Value>,
}


#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct IPAuthorizationRequest {
    ticket: String,
}

#[tauri::command]
async fn fluxer_poll_ip_authorization(
    request: IPAuthorizationRequest,
    state: State<'_, AuthState>,
) -> Result<AuthResponse, String> {
    let api = state.api_base.lock().unwrap().clone();

    if api.is_empty() {
        return Err("API has not been discovered yet".into());
    }

    let client = Client::new();

    let res = client
        .get(format!("{api}/v1/auth/ip-authorization/poll"))
        .query(&[("ticket", request.ticket.as_str())])
        .send()
        .await
        .map_err(|e| format!("IP authorization polling failed: {e}"))?;

    let status = res.status();

    let body: Value = res
        .json()
        .await
        .map_err(|e| format!("Invalid IP authorization response: {e}"))?;

    if !status.is_success() {
        let message = body["message"]
            .as_str()
            .unwrap_or("IP authorization failed");

        return Ok(response(
            "error",
            Some(message.to_string()),
            None,
            None,
            None,
            None,
            None,
        ));
    }

    if body["completed"].as_bool() == Some(true) {
        let token = body["token"]
            .as_str()
            .ok_or_else(|| "Authorization completed without a token".to_string())?
            .to_string();

        let user = body.get("user").cloned();

        *state.token.lock().unwrap() = Some(token.clone());

        return Ok(response(
            "success",
            None,
            Some(token),
            user,
            None,
            None,
            None,
        ));
    }

    Ok(response(
        "pending",
        Some("Waiting for email approval...".into()),
        None,
        None,
        Some(request.ticket),
        None,
        None,
    ))
}


#[tauri::command]
async fn fluxer_solve_captcha(
    challenge: serde_json::Value,
) -> Result<String, String> {
    // Run proof-of-work off the async executor thread.
    tokio::task::spawn_blocking(move || {
        let challenge: Challenge =
            serde_json::from_value(challenge)
                .map_err(|e| format!("Invalid ALTCHA challenge: {e}"))?;

        let solution = solve_challenge(
            SolveChallengeOptions::new(&challenge)
        )
        .map_err(|e| format!("ALTCHA solver failed: {e}"))?
        .ok_or_else(|| {
            "ALTCHA solving timed out after 90 seconds".to_string()
        })?;

        // Fluxer expects:
        // Base64(JSON({ challenge, solution }))
        let payload = serde_json::json!({
            "challenge": challenge,
            "solution": solution
        });

        let json = serde_json::to_vec(&payload)
            .map_err(|e| format!("Could not serialize solution: {e}"))?;

        Ok(STANDARD.encode(json))
    })
    .await
    .map_err(|e| format!("ALTCHA worker failed: {e}"))?
}


fn response(
    kind: &str,
    message: Option<String>,
    token: Option<String>,
    user: Option<Value>,
    ticket: Option<String>,
    challenge: Option<Value>,
    methods: Option<Value>,
) -> AuthResponse {
    AuthResponse {
        kind: kind.to_string(),
        message,
        token,
        user,
        ticket,
        challenge,
        methods,
    }
}

async fn discover_api(client: &Client) -> Result<String, String> {
    let res = client
        .get("https://fluxer.app/.well-known/fluxer")
        .send()
        .await
        .map_err(|e| format!("API discovery failed: {e}"))?;

    let body: Value = res
        .json()
        .await
        .map_err(|e| format!("Invalid discovery response: {e}"))?;

    body["endpoints"]["api_public"]
        .as_str()
        .map(|s| s.trim_end_matches('/').to_string())
        .ok_or_else(|| "Public API endpoint missing".to_string())
}

async fn parse_auth_body(
    state: &AuthState,
    status: reqwest::StatusCode,
    body: Value,
) -> Result<AuthResponse, String> {
    if status.is_success() {
        if let Some(token) = body["token"].as_str() {
            let token = token.to_string();

            *state.token.lock().unwrap() = Some(token.clone());

            return Ok(response(
                "success",
                None,
                Some(token),
                body.get("user").cloned(),
                None,
                None,
                None,
            ));
        }

        if body["mfa"].as_bool() == Some(true) {
            return Ok(response(
                "mfa",
                Some("Additional authentication required".into()),
                None,
                None,
                body["ticket"].as_str().map(String::from),
                None,
                body.get("allowed_methods").cloned(),
            ));
        }
    }

    let code = body["code"].as_str().unwrap_or("UNKNOWN_ERROR");

    match code {
        "CAPTCHA_REQUIRED" => {
            Ok(response(
                "captcha",
                Some("ALTCHA challenge required".into()),
                None,
                None,
                None,
                body.get("altcha_challenge").cloned(),
                None,
            ))
        }

        "IP_AUTHORIZATION_REQUIRED" => {
            Ok(response(
                "ip_auth",
                Some("Check your email to authorize this login".into()),
                None,
                None,
                body["ticket"].as_str().map(String::from),
                None,
                None,
            ))
        }

        "INVALID_EMAIL_OR_PASSWORD" | "INVALID_LOGIN_OR_PASSWORD" => {
            Ok(response(
                "error",
                Some("Invalid username or password".into()),
                None,
                None,
                None,
                None,
                None,
            ))
        }

        "SSO_REQUIRED" => {
            Ok(response(
                "sso",
                Some("This instance requires single sign-on".into()),
                None,
                None,
                None,
                None,
                None,
            ))
        }

        _ => {
            let message = body["message"]
                .as_str()
                .unwrap_or("Authentication failed");

            Ok(response(
                "error",
                Some(format!("{message} (HTTP {})", status.as_u16())),
                None,
                None,
                None,
                None,
                None,
            ))
        }
    }
}


async fn solve_altcha(challenge_json: Value) -> Result<String, String> {
    tokio::task::spawn_blocking(move || {
        let challenge: Challenge = serde_json::from_value(
            challenge_json.clone()
        ).map_err(|e| format!("Invalid ALTCHA challenge: {e}"))?;

        let solution = solve_challenge(
            SolveChallengeOptions::new(&challenge)
        )
        .map_err(|e| format!("ALTCHA solver error: {e}"))?
        .ok_or_else(|| {
            "ALTCHA solver timed out after 90 seconds".to_string()
        })?;

        let payload = json!({
            "challenge": challenge_json,
            "solution": solution
        });

        let encoded = STANDARD.encode(
            serde_json::to_vec(&payload)
                .map_err(|e| format!("ALTCHA serialization error: {e}"))?
        );

        if encoded.len() > 4096 {
            return Err("ALTCHA token exceeds the API limit".to_string());
        }

        Ok(encoded)
    })
    .await
    .map_err(|e| format!("ALTCHA worker error: {e}"))?
}

async fn parse_auth_response(
    _client: &Client,
    state: &AuthState,
    _api: &str,
    res: reqwest::Response,
) -> Result<AuthResponse, String> {
    let status = res.status();
    let body: Value = res
        .json()
        .await
        .map_err(|e| format!("Invalid auth response: {e}"))?;

    parse_auth_body(state, status, body).await
}

#[tauri::command]
async fn fluxer_login(
    request: LoginRequest,
    state: State<'_, AuthState>,
) -> Result<AuthResponse, String> {
    let client = Client::new();
    let api = discover_api(&client).await?;

    *state.api_base.lock().unwrap() = api.clone();

    let mut captcha_token: Option<String> = None;

    // Initial request plus up to two CAPTCHA retries.
    for attempt in 0..3 {
        let mut req = client
            .post(format!("{api}/v1/auth/login"))
            .json(&json!({
                "login": request.login,
                "password": request.password
            }));

        if let Some(ref token) = captcha_token {
            req = req.header("X-Captcha-Token", token);
        }

        let res = req
            .send()
            .await
            .map_err(|e| format!("Login request failed: {e}"))?;

        let status = res.status();

        let body: Value = res
            .json()
            .await
            .map_err(|e| format!("Invalid login response: {e}"))?;

        let code = body["code"].as_str().unwrap_or("");

        if code == "CAPTCHA_REQUIRED" || code == "INVALID_CAPTCHA" {
            if attempt == 2 {
                return Ok(response(
                    "error",
                    Some("CAPTCHA retry limit reached".into()),
                    None,
                    None,
                    None,
                    None,
                    None,
                ));
            }

            let challenge = body
                .get("altcha_challenge")
                .cloned()
                .ok_or_else(|| "CAPTCHA response missing challenge".to_string())?;

            captcha_token = Some(solve_altcha(challenge).await?);

            continue;
        }

        return parse_auth_body(&state, status, body).await;
    }

    Err("Login retry loop ended unexpectedly".into())
}


#[tauri::command]
async fn fluxer_mfa(
    request: MfaRequest,
    state: State<'_, AuthState>,
) -> Result<AuthResponse, String> {
    let api = state.api_base.lock().unwrap().clone();

    if api.is_empty() {
        return Err("API has not been discovered yet".into());
    }

    let client = Client::new();

    let res = client
        .post(format!("{api}/v1/auth/login/mfa/totp"))
        .json(&json!({
            "ticket": request.ticket,
            "code": request.code
        }))
        .send()
        .await
        .map_err(|e| format!("MFA request failed: {e}"))?;

    parse_auth_response(&client, &state, &api, res).await
}

#[tauri::command]
async fn fluxer_logout(
    state: State<'_, AuthState>,
) -> Result<(), String> {
    *state.token.lock().unwrap() = None;
    Ok(())
}

#[tauri::command]
async fn fluxer_get_session(
    state: State<'_, AuthState>,
) -> Result<Option<String>, String> {
    Ok(state.token.lock().unwrap().clone())
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .manage(AuthState {
            api_base: Mutex::new(String::new()),
            token: Mutex::new(None),
        })
        .invoke_handler(tauri::generate_handler![
            fluxer_login,
            fluxer_mfa,
            fluxer_logout,
            fluxer_get_session,
            fluxer_solve_captcha,
            fluxer_poll_ip_authorization
        ])
        .run(tauri::generate_context!())
        .expect("error while running Tauri application");
}
