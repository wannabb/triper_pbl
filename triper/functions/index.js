
const { setGlobalOptions } = require("firebase-functions");
const { onRequest } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");

const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } =  require("firebase-admin/firestore");

const {
  defineSecret,
  defineString,
} = require("firebase-functions/params");

const {
  randomUUID,
  createPublicKey,
  publicEncrypt,
  constants,
} = require("node:crypto");

const logger = require("firebase-functions/logger");

initializeApp();


const db = getFirestore();

setGlobalOptions({
  maxInstances: 10,
  region: "asia-northeast3",
});




//codef ci cs, pk까지
const CODEF_CLIENT_ID = defineSecret("CODEF_CLIENT_ID");
const CODEF_CLIENT_SECRET = defineSecret("CODEF_CLIENT_SECRET");
const CODEF_PUBLIC_KEY = defineString("CODEF_PUBLIC_KEY");

// CODEF 카드사별 설정
// 기준: 사용자가 제공한 승인내역 API 명세 (2026.10.20)

const CODEF_CARD_ORGANIZATIONS = Object.freeze({
  "0301": {
    name: "KB카드",
    maxPeriodMonths: 12,
    chunkMonths: 12,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0302": {
    name: "현대카드",
    maxPeriodMonths: 3,
    chunkMonths: 3,
    supportsCardName: false,
    supportsDuplicateCardIdx: true,
    supportsMemberStoreInfo: true,
  },
  "0303": {
    name: "삼성카드",
    maxPeriodMonths: 12,
    chunkMonths: 12,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0304": {
    name: "NH카드",
    maxPeriodMonths: 12,
    chunkDays: 92,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0305": {
    name: "BC카드",
    maxPeriodMonths: 9,
    chunkMonths: 9,
    overseasMaxPeriodMonths: 4,
    overseasChunkMonths: 2,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0306": {
    name: "신한카드",
    maxPeriodMonths: 6,
    chunkMonths: 3,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0307": {
    name: "씨티카드",
    maxPeriodMonths: 12,
    chunkMonths: 12,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0309": {
    name: "우리카드",
    maxPeriodMonths: 12,
    chunkMonths: 12,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0311": {
    name: "롯데카드",
    maxPeriodMonths: 6,
    chunkMonths: 6,
    supportsCardName: true,
    supportsDuplicateCardIdx: true,
    supportsMemberStoreInfo: true,
  },
  "0313": {
    name: "하나카드",
    maxPeriodMonths: 18,
    chunkMonths: 3,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0315": {
    name: "전북카드",
    maxPeriodMonths: 48,
    chunkMonths: 48,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0316": {
    name: "광주카드",
    maxPeriodMonths: 120,
    chunkMonths: 12,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0320": {
    name: "수협카드",
    maxPeriodMonths: 12,
    chunkMonths: 6,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: true,
  },
  "0321": {
    name: "제주카드",
    maxPeriodMonths: null,
    chunkMonths: null,
    supportsCardName: false,
    supportsDuplicateCardIdx: false,
    supportsMemberStoreInfo: false,
  },
});

// CODEF 사용자 인증정보 RSA 암호화
function encryptCodefValue(plainText) {
  const base64PublicKey = CODEF_PUBLIC_KEY.value();

  if (
    typeof plainText !== "string" ||
    !plainText.length ||
    !base64PublicKey
  ) {
    throw new Error("Invalid CODEF encryption input");
  }

  const publicKey = createPublicKey({
    key: Buffer.from(base64PublicKey, "base64"),
    format: "der",
    type: "spki",
  });

  const encrypted = publicEncrypt(
    {
      key: publicKey,
      padding: constants.RSA_PKCS1_PADDING,
    },
    Buffer.from(plainText, "utf8")
  );

  return encrypted.toString("base64");
}

// 한국 시간 기준 날짜를 YYYYMMDD 형식으로 반환
function formatKoreaDate(date) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Seoul",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(date);

  const values = Object.fromEntries(
    parts.map(({ type, value }) => [type, value])
  );

  return `${values.year}${values.month}${values.day}`;
}

// CODEF 날짜 조회 범위 계산
function getCodefDateRange(requestedAt = new Date()) {
  const start = new Date(requestedAt.getTime() - 48 * 60 * 60 * 1000);

  return {
    startDate: formatKoreaDate(start),
    endDate: formatKoreaDate(requestedAt),
  };
}

// CODEF 승인 일시를 한국 시간 기준 Date로 변환
function parseCodefApprovalDate(item) {
  const date = item?.resUsedDate;
  const time = item?.resUsedTime;

  if (
    typeof date !== "string" ||
    typeof time !== "string" ||
    !/^\d{8}$/.test(date) ||
    !/^\d{6}$/.test(time)
  ) {
    return null;
  }

  const year = Number(date.slice(0, 4));
  const month = Number(date.slice(4, 6));
  const day = Number(date.slice(6, 8));

  const hour = Number(time.slice(0, 2));
  const minute = Number(time.slice(2, 4));
  const second = Number(time.slice(4, 6));

  // 실제 존재하는 날짜인지 검증
  const validation = new Date(
    Date.UTC(year, month - 1, day, hour, minute, second)
  );

  if (
    validation.getUTCFullYear() !== year ||
    validation.getUTCMonth() !== month - 1 ||
    validation.getUTCDate() !== day ||
    validation.getUTCHours() !== hour ||
    validation.getUTCMinutes() !== minute ||
    validation.getUTCSeconds() !== second
  ) {
    return null;
  }

  const iso =
    `${date.slice(0, 4)}-${date.slice(4, 6)}-${date.slice(6, 8)}` +
    `T${time.slice(0, 2)}:${time.slice(2, 4)}:${time.slice(4, 6)}+09:00`;

  return Date.parse(iso);
}

// 요청 시점 기준 최근 48시간 승인내역 필터링
function filterRecentCodefApprovals(items, requestedAt = new Date()) {
  const end = requestedAt.getTime();
  const start = end - 48 * 60 * 60 * 1000;

  return items.filter((item) => {
    const timestamp = parseCodefApprovalDate(item);

    return timestamp !== null &&
      timestamp >= start &&
      timestamp <= end;
  });
}

// CODEF Access Token 캐시
let cachedCodefToken = null;
let codefTokenRequest = null;

// 카카오 개발자 사이트 앱 ID
const KAKAO_APP_ID = "1636094";

exports.kakaoLogin = onRequest(async (req, res) => {
  // POST만 허용
  if (req.method !== "POST") {
    return res.status(405).json({
      error: "Method not allowed",
    });
  }

  let stage = "start";

  try {
    const accessToken = req.body?.accessToken;

    if (
      typeof accessToken !== "string" ||
      accessToken.length === 0 ||
      accessToken.length > 10000
    ) {
      return res.status(400).json({
        error: "Invalid access token",
      });
    }

    // 1. 카카오 액세스 토큰 검증
    stage = "kakao_token_verify";

    const tokenResponse = await fetch(
      "https://kapi.kakao.com/v1/user/access_token_info",
      {
        headers: {
          Authorization: `Bearer ${accessToken}`,
        },
      }
    );

    if (!tokenResponse.ok) {
      return res.status(401).json({
        error: "Invalid Kakao token",
      });
    }

    const tokenInfo = await tokenResponse.json();

    // 카카오 앱 ID 확인
    if (String(tokenInfo.app_id) !== KAKAO_APP_ID) {
      return res.status(401).json({
        error: "Kakao app mismatch",
      });
    }

    // 2. 카카오 사용자 정보 조회
    stage = "kakao_user_info";

    const userResponse = await fetch(
      "https://kapi.kakao.com/v2/user/me",
      {
        headers: {
          Authorization: `Bearer ${accessToken}`,
        },
      }
    );

    if (!userResponse.ok) {
      return res.status(401).json({
        error: "Failed to retrieve Kakao user",
      });
    }

    const kakaoUser = await userResponse.json();

    if (!kakaoUser.id) {
      return res.status(401).json({
        error: "Kakao user ID missing",
      });
    }

    // 3. 카카오 회원번호를 Firebase UID로 사용
    const uid = `kakao_${kakaoUser.id}`;

    const nickname =
      kakaoUser.kakao_account?.profile?.nickname;

    const auth = getAuth();

    // 4. Firebase 계정 조회 또는 생성
    let firebaseUser;

    stage = "firebase_get_user";

    try {
      firebaseUser = await auth.getUser(uid);
    } catch (error) {
      if (error.code !== "auth/user-not-found") {
        throw error;
      }

      stage = "firebase_create_user";

      try {
        firebaseUser = await auth.createUser({
          uid,
          ...(nickname ? { displayName: nickname } : {}),
        });
      } catch (createError) {
        // 동시에 같은 계정이 생성된 경우
        if (createError.code !== "auth/uid-already-exists") {
          throw createError;
        }

        stage = "firebase_get_user_after_create";

        firebaseUser = await auth.getUser(uid);
      }
    }

    // 5. Firebase Custom Token 발급
    stage = "firebase_custom_token";

    const customToken = await auth.createCustomToken(
      firebaseUser.uid
    );

    return res.status(200).json({
      customToken,
    });

  } catch (error) {
    logger.error("Kakao login failed", {
      stage,
      code: error.code,
      message: error.message,
      stack: error.stack,
    });

    return res.status(500).json({
      error: "Internal server error",
      stage,
      code: error.code || "UNKNOWN",
      message: error.message || "Unknown error",
    });
  }
});







// =====================================================
// 카카오 회원탈퇴 전 본인 재인증
// =====================================================

exports.kakaoReauthenticate = onRequest(
  {
    cors: true,
    timeoutSeconds: 30,
    memory: "256MiB",
  },
  async (req, res) => {
    if (req.method !== "POST") {
      return res.status(405).json({
        success: false,
        message: "POST only",
      });
    }

    let uid;

    try {
      // 1. 기존 Firebase 로그인 사용자 확인
      const authorization = req.get("Authorization") || "";
      const match = authorization.match(/^Bearer (.+)$/i);

      if (!match) {
        return res.status(401).json({
          success: false,
          message: "Firebase 인증 토큰이 없습니다.",
        });
      }

      const decodedToken = await getAuth().verifyIdToken(
        match[1],
        true
      );

      uid = decodedToken.uid;

      // 카카오 계정만 허용
      if (!uid.startsWith("kakao_")) {
        return res.status(403).json({
          success: false,
          message: "카카오 계정만 재인증할 수 있습니다.",
        });
      }

      // 2. 카카오 Access Token 검증
      const accessToken = req.body?.accessToken;

      if (
        typeof accessToken !== "string" ||
        accessToken.length === 0 ||
        accessToken.length > 10000
      ) {
        return res.status(400).json({
          success: false,
          message: "카카오 인증 정보가 올바르지 않습니다.",
        });
      }

      const tokenResponse = await fetch(
        "https://kapi.kakao.com/v1/user/access_token_info",
        {
          headers: {
            Authorization: `Bearer ${accessToken}`,
          },
          signal: AbortSignal.timeout(10000),
        }
      );

      if (!tokenResponse.ok) {
        return res.status(401).json({
          success: false,
          message: "카카오 인증에 실패했습니다.",
        });
      }

      const tokenInfo = await tokenResponse.json();

      if (String(tokenInfo.app_id) !== KAKAO_APP_ID) {
        return res.status(401).json({
          success: false,
          message: "카카오 앱 정보가 일치하지 않습니다.",
        });
      }

      // 3. 카카오 사용자 정보 확인
      const userResponse = await fetch(
        "https://kapi.kakao.com/v2/user/me",
        {
          headers: {
            Authorization: `Bearer ${accessToken}`,
          },
          signal: AbortSignal.timeout(10000),
        }
      );

      if (!userResponse.ok) {
        return res.status(401).json({
          success: false,
          message: "카카오 사용자 정보를 확인할 수 없습니다.",
        });
      }

      const kakaoUser = await userResponse.json();

      if (
        !kakaoUser.id ||
        `kakao_${kakaoUser.id}` !== uid
      ) {
        return res.status(403).json({
          success: false,
          message: "현재 로그인된 카카오 계정과 일치하지 않습니다.",
        });
      }

      // 4. 기존 Firebase 계정에 대해서만 Custom Token 발급
      await getAuth().getUser(uid);

      const customToken = await getAuth().createCustomToken(uid);

      return res.status(200).json({
        success: true,
        customToken,
      });

    } catch (error) {
      logger.error("Kakao reauthentication failed", {
        uid,
        code: error.code,
        message: error.message,
      });

      return res.status(500).json({
        success: false,
        message: "카카오 본인 재확인에 실패했습니다.",
      });
    }
  }
);


// =====================================================
// CODEF OAuth 2.0
// =====================================================

const CODEF_TOKEN_URL = "https://oauth.codef.io/oauth/token";
const CODEF_ACCOUNT_CREATE_URL =
  "https://development.codef.io/v1/account/create";
const CODEF_CONNECTED_ID_LIST_URL =
  "https://development.codef.io/v1/account/connectedId-list";
const CODEF_ACCOUNT_LIST_URL =
  "https://development.codef.io/v1/account/list";
  const CODEF_CARD_APPROVAL_URL =
  "https://development.codef.io/v1/kr/card/p/account/approval-list";
  const CODEF_ACCOUNT_DELETE_URL =
  "https://development.codef.io/v1/account/delete";
/**
 * CODEF Access Token 발급
 *
 * 주의:
 * 이 함수는 CODEF Secret이 연결된 Cloud Function 내부에서 호출해야 한다.
 */
async function requestCodefAccessToken() {
  const clientId = CODEF_CLIENT_ID.value();
  const clientSecret = CODEF_CLIENT_SECRET.value();

  if (!clientId || !clientSecret) {
    throw new Error("CODEF credentials are missing");
  }

  const authHeader = Buffer
    .from(`${clientId}:${clientSecret}`)
    .toString("base64");

  const response = await fetch(CODEF_TOKEN_URL, {
    method: "POST",
    headers: {
      Accept: "application/json",
      "Content-Type": "application/x-www-form-urlencoded",
      Authorization: `Basic ${authHeader}`,
    },
    body: new URLSearchParams({
      grant_type: "client_credentials",
      scope: "read",
    }),
    signal: AbortSignal.timeout(15000),
  });

  if (!response.ok) {
    throw new Error(
      `CODEF OAuth HTTP error: ${response.status}`
    );
  }

  const data = await response.json();

  if (
    typeof data.access_token !== "string" ||
    data.access_token.length === 0 ||
    !Number.isFinite(Number(data.expires_in)) ||
    Number(data.expires_in) <= 0
  ) {
    throw new Error("Invalid CODEF OAuth response");
  }

  return {
    accessToken: data.access_token,
    expiresIn: Number(data.expires_in),
    expiresAt: Date.now() + Number(data.expires_in) * 1000,
  };
}

/**
 * CODEF Access Token 재사용
 *
 * 유효기간이 5분 이상 남아 있으면 기존 토큰 사용
 * 만료가 임박했거나 캐시가 없으면 새 토큰 발급
 */
async function getCodefAccessToken() {
  const now = Date.now();

  // 기존 토큰이 유효하면 재사용
  if (
    cachedCodefToken &&
    cachedCodefToken.expiresAt > now + 5 * 60 * 1000
  ) {
    return cachedCodefToken.accessToken;
  }

  // 이미 토큰 발급 요청이 진행 중이면 해당 요청 재사용
  if (!codefTokenRequest) {
    codefTokenRequest = requestCodefAccessToken()
      .then((token) => {
        cachedCodefToken = token;
        return token;
      })
      .finally(() => {
        codefTokenRequest = null;
      });
  }

  const token = await codefTokenRequest;

  return token.accessToken;
}


/**
 * CODEF 공통 API 요청
 *
 * - JSON 요청 데이터를 UTF-8 URL 인코딩
 * - Bearer Access Token 사용
 * - CODEF 응답 URL 디코딩 및 JSON 파싱
 */
async function requestCodefApi(
  url,
  accessToken,
  body,
  timeoutMs = 45000
) {
  const encodedBody = encodeURIComponent(
    JSON.stringify(body)
  );

  const response = await fetch(url, {
    method: "POST",
    headers: {
      Accept: "application/json",
      "Content-Type": "application/json",
      Authorization: `Bearer ${accessToken}`,
    },
    body: encodedBody,
    signal: AbortSignal.timeout(timeoutMs),
  });

  const rawText = await response.text();

  // CODEF 응답 URL 디코딩
  let decodedText = rawText;

  try {
    decodedText = decodeURIComponent(
      rawText.replace(/\+/g, " ")
    );
  } catch {
    // 이미 디코딩된 응답이면 원본 사용
  }

  let data;

  try {
    data = JSON.parse(decodedText);
  } catch {
    throw new Error("Invalid CODEF API response");
  }

  if (!response.ok) {
    const error = new Error(
      `CODEF API HTTP error: ${response.status}`
    );

    error.status = response.status;
    error.code = data?.result?.code || "CODEF_HTTP_ERROR";

    throw error;
  }

  return data;
}


// =====================================================
// CODEF 사용자별 요청 제한
// =====================================================

const CODEF_COOLDOWN_MS = 3 * 60 * 60 * 1000;
const CODEF_LOCK_MS = 60 * 1000;



function createUsageError(status, code, message, extra = {}) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  Object.assign(error, extra);
  return error;
}

/**
 * 요청 가능 여부 확인 및 중복 요청 잠금
 */

async function reserveCodefRequest(uid) {
  const ref = db.collection("codefUsage").doc(uid);
  const requestId = randomUUID();

  const now = Date.now();

  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const data = snapshot.exists ? snapshot.data() : {};

    // 이미 진행 중인 요청이 있는지 확인
    if (Number(data.inProgressUntilMs || 0) > now) {
      throw createUsageError(
        409,
        "REQUEST_IN_PROGRESS",
        "이미 요청이 진행 중입니다."
      );
    }

    // 마지막 성공 요청 이후 3시간 제한
    const lastSuccessAtMs = Number(data.lastSuccessAtMs || 0);

    if (lastSuccessAtMs > 0) {
      const nextAllowedAt = lastSuccessAtMs + CODEF_COOLDOWN_MS;

      if (now < nextAllowedAt) {
        const retryAfterSeconds = Math.ceil(
          (nextAllowedAt - now) / 1000
        );

        throw createUsageError(
          429,
          "COOLDOWN_ACTIVE",
          "마지막 성공 요청 이후 3시간이 지나지 않았습니다.",
          { retryAfterSeconds }
        );
      }
    }

    // 요청 진행 중 잠금
    transaction.set(
      ref,
      {
        inProgressRequestId: requestId,
        inProgressUntilMs: now + CODEF_LOCK_MS,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  });

  return { ref, requestId };
}

/**
 * 
 */

async function completeCodefRequest(reservation) {
  const { ref, requestId } = reservation;

  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);

    if (!snapshot.exists) {
      throw new Error("CODEF usage document missing");
    }

    const data = snapshot.data();

    // 본인이 획득한 요청 잠금인지 확인
    if (data.inProgressRequestId !== requestId) {
      throw new Error("CODEF request lock mismatch");
    }

    transaction.set(
      ref,
      {
        // 마지막 성공 시각 기록
        lastSuccessAtMs: Date.now(),

        // 요청 잠금 해제
        inProgressRequestId: FieldValue.delete(),
        inProgressUntilMs: FieldValue.delete(),

        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  });
}


/**
 * 
 */
async function releaseCodefRequest(reservation) {
  const { ref, requestId } = reservation;

  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);

    if (!snapshot.exists) {
      return;
    }

    const data = snapshot.data();

    // 본인이 획득한 잠금만 해제
    if (data.inProgressRequestId !== requestId) {
      return;
    }

    transaction.set(
      ref,
      {
        inProgressRequestId: FieldValue.delete(),
        inProgressUntilMs: FieldValue.delete(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  });
}

// =====================================================
// CODEF OAuth 테스트 함수
// =====================================================


exports.codefTokenTest = onRequest(
  {
    secrets: [CODEF_CLIENT_ID, CODEF_CLIENT_SECRET],
    timeoutSeconds: 30,
    memory: "256MiB",
  },
  async (req, res) => {
    if (req.method !== "POST") {
      return res.status(405).json({
        error: "METHOD_NOT_ALLOWED",
      });
    }

    // 1. Firebase ID Token 검증
    try {
      const authorization = req.get("Authorization") || "";
      const match = authorization.match(/^Bearer (.+)$/i);

      if (!match) {
        return res.status(401).json({
          error: "UNAUTHORIZED",
        });
      }

      await getAuth().verifyIdToken(match[1]);

    } catch (error) {
      return res.status(401).json({
        error: "INVALID_FIREBASE_TOKEN",
      });
    }

    // 2. CODEF Access Token 발급 또는 캐시 재사용
    try {
      await getCodefAccessToken();

      return res.status(200).json({
        success: true,
        message: "CODEF 인증이 정상적으로 완료되었습니다.",
      });

    } catch (error) {
      logger.error("CODEF OAuth test failed", {
        message: error.message,
      });

      return res.status(502).json({
        success: false,
        error: "CODEF_REQUEST_FAILED",
        message: "CODEF 인증 요청에 실패했습니다.",
      });
    }
  }
);


// =====================================================
// CODEF 카드 계정 등록
// =====================================================


exports.codefRegisterCardAccount = onRequest(
  {
    cors: true,
    secrets: [CODEF_CLIENT_ID, CODEF_CLIENT_SECRET],
    timeoutSeconds: 60,
    memory: "256MiB",
  },
  async (req, res) => {
    if (req.method !== "POST") {
      return res.status(405).json({
        success: false,
        message: "POST only",
      });
    }

    // 1. Firebase 사용자 인증
    const authorization = req.get("Authorization") || "";
    const match = authorization.match(/^Bearer (.+)$/i);

    if (!match) {
      return res.status(401).json({
        success: false,
        message: "인증 토큰이 없습니다.",
      });
    }

    let uid;

    try {
      const decodedToken = await getAuth().verifyIdToken(match[1]);
      uid = decodedToken.uid;
    } catch {
      return res.status(401).json({
        success: false,
        message: "인증에 실패했습니다.",
      });
    }

    const { organization, id, password } = req.body || {};

    // 2. 입력값 검증
    if (
      typeof organization !== "string" ||
      !Object.prototype.hasOwnProperty.call(
        CODEF_CARD_ORGANIZATIONS,
        organization
      ) ||
      typeof id !== "string" ||
      id.trim().length === 0 ||
      id.length > 200 ||
      typeof password !== "string" ||
      password.length === 0 ||
      password.length > 200
    ) {
      return res.status(400).json({
        success: false,
        message: "카드사 또는 로그인 정보가 올바르지 않습니다.",
      });
    }

    const connectionRef = db.collection("codefConnections").doc(uid);
    const requestId = randomUUID();

    // 3. 등록 중복 방지: Firestore 트랜잭션으로 선점
    try {
      await db.runTransaction(async (transaction) => {
        const snapshot = await transaction.get(connectionRef);

        if (snapshot.exists) {
          throw createUsageError(
            409,
            "CARD_ALREADY_CONNECTED",
            "이미 등록된 카드사가 있습니다. 기존 카드사 연동을 먼저 해제해주세요."
          );
        }

        transaction.create(connectionRef, {
          status: "registering",
          requestId,
          organization,
          businessType: "CD",
          createdAt: FieldValue.serverTimestamp(),
        });
      });
    } catch (error) {
      if (error.code === "CARD_ALREADY_CONNECTED") {
        return res.status(409).json({
          success: false,
          code: error.code,
          message: error.message,
        });
      }

      logger.error("CODEF registration reservation failed", {
        uid,
        message: error.message,
      });

      return res.status(500).json({
        success: false,
        message: "카드 등록을 시작하지 못했습니다.",
      });
    }

    try {
      // 4. 사용자 비밀번호 RSA 암호화
      const encryptedPassword = encryptCodefValue(password);

      // 5. CODEF Access Token
      const accessToken = await getCodefAccessToken();

      // 6. CODEF 계정 등록
      const requestBody = {
        accountList: [
          {
            countryCode: "KR",
            businessType: "CD",
            organization,
            clientType: "P",
            loginType: "1",
            id: id.trim(),
            password: encryptedPassword,
          },
        ],
      };

      const result = await requestCodefApi(
        CODEF_ACCOUNT_CREATE_URL,
        accessToken,
        requestBody
      );

      if (
        result.result?.code !== "CF-00000" ||
        typeof result.data?.connectedId !== "string" ||
        !result.data.connectedId
      ) {
        throw new Error("CODEF_ACCOUNT_CREATE_FAILED");
      }
      // 7. 등록 성공 후 Firestore 상태 확정
await db.runTransaction(async (transaction) => {
  const snapshot = await transaction.get(connectionRef);

  if (
    !snapshot.exists ||
    snapshot.data().requestId !== requestId ||
    snapshot.data().status !== "registering"
  ) {
    throw new Error("REGISTRATION_STATE_MISMATCH");
  }

  transaction.set(connectionRef, {
    connectedId: result.data.connectedId,
    organization,
    businessType: "CD",
    status: "connected",
    connectedAt: FieldValue.serverTimestamp(),
  });
});

      return res.status(200).json({
        success: true,
        message: "카드사 연동이 완료되었습니다.",
      });
    } catch (error) {
      logger.error("CODEF card registration failed", {
        uid,
        organization,
        code: error.code,
        message: error.message,
      });

      // 8. 본인이 만든 임시 등록 문서만 정리
      try {
        await db.runTransaction(async (transaction) => {
          const snapshot = await transaction.get(connectionRef);

          if (
            snapshot.exists &&
            snapshot.data().requestId === requestId &&
            snapshot.data().status === "registering"
          ) {
            transaction.delete(connectionRef);
          }
        });
      } catch (cleanupError) {
        logger.error("CODEF registration cleanup failed", {
          uid,
          message: cleanupError.message,
        });
      }

      return res.status(502).json({
        success: false,
        message: "카드사 등록에 실패했습니다. 입력 정보를 확인해주세요.",
      });
    }
  }
);

//codef 커넥티드 아이디 정리 함수
exports.codefDisconnectCardAccount = onRequest(
  {
    cors: true,
    secrets: [CODEF_CLIENT_ID, CODEF_CLIENT_SECRET],
    timeoutSeconds: 60,
    memory: "256MiB",
  },
  async (req, res) => {
    if (req.method !== "POST") {
      return res.status(405).json({
        success: false,
        message: "POST only",
      });
    }

    // 1. Firebase 인증
    const authorization = req.get("Authorization") || "";
    const match = authorization.match(/^Bearer (.+)$/i);

    if (!match) {
      return res.status(401).json({
        success: false,
        message: "인증 토큰이 없습니다.",
      });
    }

    let uid;

    try {
      const decodedToken = await getAuth().verifyIdToken(match[1]);
      uid = decodedToken.uid;
    } catch {
      return res.status(401).json({
        success: false,
        message: "인증에 실패했습니다.",
      });
    }

    const connectionRef = db.collection("codefConnections").doc(uid);

    try {
      // 2. 기존 연결 정보 확인
      const snapshot = await connectionRef.get();

      if (!snapshot.exists) {
        return res.status(404).json({
          success: false,
          message: "연결된 카드사가 없습니다.",
        });
      }

      const connection = snapshot.data();

      if (
        connection.status !== "connected" ||
        !connection.connectedId ||
        !connection.organization
      ) {
        return res.status(409).json({
          success: false,
          message: "현재 카드 연결 상태를 확인할 수 없습니다.",
        });
      }

      // 3. CODEF 계정 삭제 요청
      const accessToken = await getCodefAccessToken();

      const requestBody = {
        connectedId: connection.connectedId,
        accountList: [
          {
            countryCode: "KR",
            businessType: "CD",
            clientType: "P",
            organization: connection.organization,
            loginType: "1",
          },
        ],
      };

      const result = await requestCodefApi(
        CODEF_ACCOUNT_DELETE_URL,
        accessToken,
        requestBody
      );

      if (result.result?.code !== "CF-00000") {
        logger.error("CODEF account deletion rejected", {
          uid,
          code: result.result?.code,
        });

        return res.status(502).json({
          success: false,
          message: "CODEF 측 연동 해제에 실패했습니다.",
        });
      }

      // 4. CODEF 삭제 성공 후 Firestore 문서 삭제
      await db.runTransaction(async (transaction) => {
        const latest = await transaction.get(connectionRef);

        if (
          !latest.exists ||
          latest.data().connectedId !== connection.connectedId
        ) {
          throw new Error("CONNECTION_STATE_MISMATCH");
        }

        transaction.delete(connectionRef);
      });

      return res.status(200).json({
        success: true,
        message: "카드사 연동이 해제되었습니다.",
      });
    } catch (error) {
      logger.error("CODEF disconnect failed", {
        uid,
        code: error.code,
        message: error.message,
      });

      return res.status(500).json({
        success: false,
        message: "카드사 연동 해제 처리 중 오류가 발생했습니다.",
      });
    }
  }
);


// =====================================================
// CODEF 카드 연결 상태 조회
// =====================================================

exports.codefGetConnectionStatus = onRequest(
  {
    cors: true,
    timeoutSeconds: 30,
    memory: "256MiB",
  },
  async (req, res) => {
    if (req.method !== "POST") {
      return res.status(405).json({
        success: false,
        message: "POST only",
      });
    }

    const authorization = req.get("Authorization") || "";
    const match = authorization.match(/^Bearer (.+)$/i);

    if (!match) {
      return res.status(401).json({
        success: false,
        message: "인증 토큰이 없습니다.",
      });
    }

    let uid;

    try {
      const decodedToken = await getAuth().verifyIdToken(match[1]);
      uid = decodedToken.uid;
    } catch {
      return res.status(401).json({
        success: false,
        message: "인증에 실패했습니다.",
      });
    }

    try {
      const snapshot = await db
        .collection("codefConnections")
        .doc(uid)
        .get();

      if (!snapshot.exists) {
        return res.status(200).json({
          success: true,
          connected: false,
        });
      }

      const connection = snapshot.data();

      return res.status(200).json({
        success: true,
        connected: connection.status === "connected",
        registering: connection.status === "registering",
        organization:
          connection.status === "connected"
            ? connection.organization
            : null,
      });
    } catch (error) {
      logger.error("CODEF connection status failed", {
        uid,
        message: error.message,
      });

      return res.status(500).json({
        success: false,
        message: "카드사 연결 상태를 확인하지 못했습니다.",
      });
    }
  }
);


// 승인내역 조회 함수
exports.codefGetCardApprovals = onRequest(
  {
    cors: true,
    secrets: [CODEF_CLIENT_ID, CODEF_CLIENT_SECRET],
    timeoutSeconds: 300,
    memory: "256MiB",
  },
  async (req, res) => {
    if (req.method !== "POST") {
      return res.status(405).send("POST only");
    }

    // 1. Firebase 사용자 인증
    const authorization = req.get("Authorization") || "";
    const match = authorization.match(/^Bearer (.+)$/i);

    if (!match) {
      return res.status(401).json({
        success: false,
        message: "인증 토큰이 없습니다.",
      });
    }

    let uid;

    try {
      const decodedToken = await getAuth().verifyIdToken(match[1]);
      uid = decodedToken.uid;
    } catch (error) {
      return res.status(401).json({
        success: false,
        message: "인증에 실패했습니다.",
      });
    }

    try {
      // 2. Firestore에서 connectedId 조회
      const connectionDoc = await db
        .collection("codefConnections")
        .doc(uid)
        .get();

      if (!connectionDoc.exists) {
        return res.status(404).json({
          success: false,
          message: "등록된 카드 계정이 없습니다.",
        });
      }

      const connection = connectionDoc.data();

const connectedId = connection.connectedId;
const organization = connection.organization;

if (
  !connectedId ||
  !organization ||
  !Object.prototype.hasOwnProperty.call(
    CODEF_CARD_ORGANIZATIONS,
    organization
  )
) {
  return res.status(400).json({
    success: false,
    message: "유효한 카드 연결 정보가 없습니다.",
  });
}
      if (!connectedId) {
  return res.status(400).json({
    success: false,
    message: "유효한 카드 연결 정보가 없습니다.",
  });
}
      // 3. 조회 기간 설정 (최근 48시간)
      const { startDate, endDate } = getCodefDateRange();

      // 4. CODEF 요청 데이터
      const requestBody = {
  organization,
  connectedId,
  startDate,
  endDate,
  orderBy: "0",
  inquiryType: "1",
  memberStoreInfoType: "1",
};
      // 5. CODEF Access Token
      const accessToken = await getCodefAccessToken();

      // 6. 승인내역 조회
      const result = await requestCodefApi(
  CODEF_CARD_APPROVAL_URL,
  accessToken,
  requestBody,
  280000
);

// 7. Flutter에 결과 전달
return res.status(200).json({
  success: result.result?.code === "CF-00000",
  codefResponse: result,
});
    } catch (error) {
      console.error("[CODEF] 승인내역 조회 실패:", error);

      return res.status(500).json({
        success: false,
        message: "승인내역 조회에 실패했습니다.",
      });
    }
  }
);


// =====================================================
// 환율 자동 갱신
// =====================================================

const RATE_API_URL = "https://open.er-api.com/v6/latest/KRW";

const RATE_DOCUMENT = db
  .collection("rates")
  .doc("current");

/**
 * 외부 환율 API에서 데이터를 가져와 검증한다.
 */
async function fetchExchangeRates() {
  const response = await fetch(RATE_API_URL, {
    signal: AbortSignal.timeout(15000),
  });

  if (!response.ok) {
    throw new Error(
      `Exchange API HTTP error: ${response.status}`
    );
  }

  const data = await response.json();

  if (data.result !== "success") {
    throw new Error("Exchange API returned unsuccessful result");
  }

  if (data.base_code !== "KRW") {
    throw new Error("Unexpected exchange rate base currency");
  }

  if (
    !data.rates ||
    typeof data.rates !== "object" ||
    Array.isArray(data.rates)
  ) {
    throw new Error("Invalid exchange rates data");
  }

  const rates = {};

  for (const [currency, value] of Object.entries(data.rates)) {
    const rate = Number(value);

    if (
      typeof currency !== "string" ||
      !/^[A-Z]{3}$/.test(currency) ||
      !Number.isFinite(rate) ||
      rate <= 0
    ) {
      continue;
    }

    rates[currency] = rate;
  }

  // 기본 통화 KRW가 정상인지 확인
  if (
    !Number.isFinite(rates.KRW) ||
    Math.abs(rates.KRW - 1) > 0.000001
  ) {
    throw new Error("Invalid KRW base rate");
  }

  // 주요 통화가 하나도 없으면 저장하지 않음
  if (!rates.USD || !rates.JPY || !rates.EUR) {
    throw new Error("Required currency rates are missing");
  }

  return {
    rates,
    providerLastUpdated: data.time_last_update_utc || null,
  };
}

/**
 * Firestore에 최신 환율 저장
 */
async function updateExchangeRates() {
  logger.info("Exchange rate update started");

  try {
    const result = await fetchExchangeRates();

    await RATE_DOCUMENT.set({
      base: "KRW",
      rates: result.rates,
      lastUpdated: FieldValue.serverTimestamp(),
      providerLastUpdated: result.providerLastUpdated,
      source: "open.er-api.com",
    });

    logger.info("Exchange rate update succeeded", {
      currencyCount: Object.keys(result.rates).length,
      providerLastUpdated: result.providerLastUpdated,
    });

  } catch (error) {
    logger.error("Exchange rate update failed", {
      message: error.message,
      stack: error.stack,
    });

    // 실패하면 기존 Firestore 데이터는 변경하지 않는다.
    throw error;
  }
}

/**
 * 한국 시간 기준 3시간마다 환율 자동 갱신
 *
 * 00:00, 03:00, 06:00, 09:00,
 * 12:00, 15:00, 18:00, 21:00
 */
exports.updateExchangeRates = onSchedule(
  {
    schedule: "0 */3 * * *",
    timeZone: "Asia/Seoul",
    timeoutSeconds: 60,
    memory: "256MiB",
  },
  async () => {
    await updateExchangeRates();
  }
);


exports.codefInspectConnectedIds = onRequest( //test
  {
    cors: true,
    secrets: [CODEF_CLIENT_ID, CODEF_CLIENT_SECRET],
    timeoutSeconds: 60,
    memory: "256MiB",
  },
  async (req, res) => {
    try {
      if (req.method !== "POST") {
        return res.status(405).json({
          error: "METHOD_NOT_ALLOWED",
        });
      }

      // 1. Firebase 사용자 인증
      const authorization = req.get("Authorization") || "";
      const match = authorization.match(/^Bearer (.+)$/i);

      if (!match) {
        return res.status(401).json({
          error: "UNAUTHORIZED",
        });
      }

      const decodedToken = await getAuth().verifyIdToken(match[1]);

      // 임시 조회 권한: 기존 등록 요청의 사용자만 허용
      if (decodedToken.uid !== "uaCYFLuPzPVQ1J8rA3jZP8dj7qg2") {
        return res.status(403).json({
          error: "FORBIDDEN",
        });
      }

      // 2. CODEF Access Token 확보
      const accessToken = await getCodefAccessToken();

      // 3. 커넥티드 아이디 목록 조회
      const result = await requestCodefApi(
        CODEF_CONNECTED_ID_LIST_URL,
        accessToken,
        {
          pageNo: 0,
        }
      );

      if (result.result?.code !== "CF-00000") {
        logger.error("CODEF connectedId list failed", {
          code: result.result?.code,
        });

        return res.status(502).json({
          error: "CODEF_API_FAILED",
        });
      }

      const data = result.data;
      const connectedIdList = data?.connectedIdList;

      if (!Array.isArray(connectedIdList)) {
        throw new Error("INVALID_CONNECTED_ID_LIST");
      }

      

    } catch (error) {
      logger.error("CODEF connectedId inspection failed", {
        code: error.code,
        message: error.message,
      });

      return res.status(500).json({
        error: "CONNECTED_ID_INSPECTION_FAILED",
      });
    }
  }
);