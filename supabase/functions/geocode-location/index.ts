
import { createClient } from "npm:@supabase/supabase-js@2";

const normalize = (value: unknown): string =>
  typeof value === "string"
    ? value.normalize("NFD")
        .replace(/[\u0300-\u036f]/g, "")
        .toLowerCase()
        .replace(/[^a-z0-9]+/g, " ")
        .trim()
    : "";

const compact = (value: unknown): string =>
  normalize(value).replace(/\s+/g, "");

const exact = (a: unknown, b: unknown): boolean =>
  compact(a) !== "" && compact(a) === compact(b);

function similarity(a: unknown, b: unknown): number {
  const x = compact(a);
  const y = compact(b);

  if (!x || !y) return 0;
  if (x === y) return 1;

  // Protect numbered and very short place names.
  if (/\d/.test(x + y) || Math.min(x.length, y.length) < 5) {
    return 0;
  }

  const d = Array.from(
    { length: x.length + 1 },
    () => Array(y.length + 1).fill(0)
  );

  for (let i = 0; i <= x.length; i++) d[i][0] = i;
  for (let j = 0; j <= y.length; j++) d[0][j] = j;

  for (let i = 1; i <= x.length; i++) {
    for (let j = 1; j <= y.length; j++) {
      d[i][j] = Math.min(
        d[i - 1][j] + 1,
        d[i][j - 1] + 1,
        d[i - 1][j - 1] +
          (x[i - 1] === y[j - 1] ? 0 : 1)
      );

      if (
        i > 1 && j > 1 &&
        x[i - 1] === y[j - 2] &&
        x[i - 2] === y[j - 1]
      ) {
        d[i][j] = Math.min(
          d[i][j],
          d[i - 2][j - 2] + 1
        );
      }
    }
  }

  return 1 -
    d[x.length][y.length] /
    Math.max(x.length, y.length);
}

const validCoordinates = (lat: unknown, lon: unknown) =>
  typeof lat === "number" &&
  typeof lon === "number" &&
  Number.isFinite(lat) &&
  Number.isFinite(lon) &&
  Math.abs(lat) <= 90 &&
  Math.abs(lon) <= 180;

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return Response.json(
      { error: "Method not allowed" },
      { status: 405 }
    );
  }

  const authorization = req.headers.get("Authorization");

  if (!authorization?.startsWith("Bearer ")) {
    return Response.json(
      { error: "Unauthorized" },
      { status: 401 }
    );
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const apiKey = Deno.env.get("GEOAPIFY_API_KEY");

  if (!supabaseUrl || !anonKey || !serviceKey || !apiKey) {
    return Response.json(
      { error: "Geocoding unavailable" },
      { status: 503 }
    );
  }

  try {
    const supabase = createClient(supabaseUrl, anonKey, {
      auth: {
        persistSession: false,
        autoRefreshToken: false
      }
    });

    const { data, error } = await supabase.auth.getUser(
      authorization.slice(7)
    );

    if (error || !data.user) {
      return Response.json(
        { error: "Unauthorized" },
        { status: 401 }
      );
    }

    const admin = createClient(supabaseUrl, serviceKey, {
      auth: {
        persistSession: false,
        autoRefreshToken: false
      }
    });

    const body = await req.json();

    const clean = (value: unknown, max: number) =>
      typeof value === "string"
        ? value.trim().slice(0, max)
        : "";

    const city = clean(body.city, 100);
    const district = clean(body.district, 100);
    const address = clean(body.address, 200);

    let neighborhood = clean(body.neighborhood, 100);

    if (!city || !district) {
      return Response.json(
        { error: "Ville et commune obligatoires" },
        { status: 400 }
      );
    }

    let reference = null;
    let neighborhoodNames = [neighborhood];

    // KOTEKA LOCAL REFERENCE

    if (neighborhood && exact(city, "Kinshasa")) {
      const { data: rows, error: referenceError } =
        await admin
          .from("quartiers_kinshasa")
          .select(
            "nom,alias,latitude,longitude,nom_verifie,coordonnees_verifiees,type"
          )
          .eq("ville", "Kinshasa")
          .eq("commune", district)
          .eq("actif", true);

      if (!referenceError && rows) {
        const ranked = rows.map(row => {
          const names = [
            row.nom,
            ...(row.alias ?? [])
          ];

          const score = Math.max(
            ...names.map(name =>
              similarity(name, neighborhood)
            )
          );

          return { row, names, score };
        }).sort((a, b) => b.score - a.score);

        const best = ranked[0];
        const second = ranked[1];

        if (
          best &&
          best.score >= 0.80 &&
          (!second || best.score - second.score >= 0.10)
        ) {
          reference = best.row;
          neighborhoodNames = best.names;
          neighborhood = best.row.nom;

          console.info(
            "[geocode] reference matched",
            JSON.stringify({
              score: best.score,
              verified: best.row.nom_verifie
            })
          );
        }
      } else {
        console.warn("[geocode] reference unavailable");
      }
    }

    // SEARCH PRIORITIES

    const queries = [];

    if (address) {
      queries.push({
        text: [address, district, city].join(", "),
        precision: "address",
        types: ["building", "amenity", "street"]
      });
    }

    if (neighborhood) {
      queries.push({
        text: [neighborhood, district, city].join(", "),
        precision: "neighborhood",
        types: ["suburb", "district"]
      });
    }

    queries.push({
      text: [district, city].join(", "),
      precision: "district",
      types: ["district", "suburb", "city"]
    });

    for (const query of queries) {

      // USE VERIFIED LOCAL COORDINATES ONLY

      if (
        query.precision === "neighborhood" &&
        reference &&
        reference.nom_verifie === true &&
        reference.coordonnees_verifiees === true &&
        validCoordinates(
          reference.latitude,
          reference.longitude
        )
      ) {
        console.info("[geocode] accepted local reference");

        return Response.json({
          latitude: reference.latitude,
          longitude: reference.longitude,
          precision: "neighborhood"
        });
      }

      // USER QUOTA

      const {
        data: userQuota,
        error: userQuotaError
      } = await admin.rpc("check_geocoding_quota", {
        p_user_id: data.user.id
      });

      if (userQuotaError) {
        return Response.json(
          { error: "Quota verification failed" },
          { status: 503 }
        );
      }

      if (userQuota !== true) {
        return Response.json(
          { error: "User geocoding quota exceeded" },
          { status: 429 }
        );
      }

      // GLOBAL QUOTA

      const {
        data: globalQuota,
        error: globalQuotaError
      } = await admin.rpc(
        "check_geocoding_global_quota"
      );

      if (globalQuotaError) {
        return Response.json(
          { error: "Global quota verification failed" },
          { status: 503 }
        );
      }

      if (globalQuota !== true) {
        return Response.json(
          { error: "Global geocoding quota exceeded" },
          { status: 429 }
        );
      }

      // GEOAPIFY SEARCH

      console.info(
        "[geocode] search",
        JSON.stringify({
          precision: query.precision
        })
      );

      const url = new URL(
        "https://api.geoapify.com/v1/geocode/search"
      );

      url.searchParams.set("text", query.text);
      url.searchParams.set("filter", "countrycode:cd");
      url.searchParams.set("lang", "fr");
      url.searchParams.set("limit", "5");
      url.searchParams.set("format", "json");
      url.searchParams.set("apiKey", apiKey);

      let result;

      try {
        const response = await fetch(url, {
          signal: AbortSignal.timeout(3500)
        });

        console.info(
          "[geocode] provider status",
          response.status
        );

        if (!response.ok) continue;

        result = await response.json();

      } catch {
        console.warn("[geocode] provider unavailable");
        continue;
      }

      console.info(
        "[geocode] results",
        JSON.stringify({
          precision: query.precision,
          count: result.results?.length ?? 0
        })
      );

      for (const place of result.results ?? []) {

        const rawConfidence = place.rank?.confidence;

        const confidence =
          typeof rawConfidence === "number" &&
          Number.isFinite(rawConfidence)
            ? rawConfidence
            : 0;

        const exactCity = [
          place.city,
          place.state,
          place.county
        ].some(value => exact(value, city));

        const exactDistrict = [
          place.name,
          place.suburb,
          place.district,
          place.city
        ].some(value => exact(value, district));

        const districtContext = [
          place.suburb,
          place.district,
          place.city,
          place.county
        ].some(value => exact(value, district));

        const districtIdentity = [
          place.name,
          place.suburb,
          place.district,
          place.city
        ].some(value => exact(value, district));

        const districtFallback =
          query.precision === "district" &&
          exactDistrict &&
          exactCity &&
          districtIdentity;

        const addressMatch = Math.max(
          similarity(place.name, address),
          similarity(place.street, address)
        );

        const neighborhoodMatch = Math.max(
          ...neighborhoodNames.flatMap(name => [
            similarity(place.name, name),
            similarity(place.suburb, name),
            similarity(place.district, name)
          ])
        );

        const reasons: string[] = [];

        if (place.country_code !== "cd") {
          reasons.push("country_mismatch");
        }

        if (!exactCity) {
          reasons.push("city_mismatch");
        }

        if (!query.types.includes(place.result_type)) {
          reasons.push("type_mismatch");
        }

        if (!validCoordinates(place.lat, place.lon)) {
          reasons.push("invalid_coordinates");
        }

        if (query.precision === "district") {
          if (!districtFallback) {
            reasons.push("district_identity_mismatch");
          }
        }

        if (query.precision === "address") {
          if (!districtContext) {
            reasons.push("district_mismatch");
          }

          if (addressMatch < 0.85) {
            reasons.push("address_name_mismatch");
          }

          if (confidence < 0.50 && addressMatch < 1) {
            reasons.push("low_confidence");
          }
        }

        if (query.precision === "neighborhood") {
          if (!districtContext) {
            reasons.push("district_mismatch");
          }

          if (neighborhoodMatch < 0.85) {
            reasons.push("neighborhood_mismatch");
          }

          if (
            confidence < 0.50 &&
            neighborhoodMatch < 1
          ) {
            reasons.push("low_confidence");
          }
        }

        console.info(
          "[geocode] candidate",
          JSON.stringify({
            precision: query.precision,
            confidence,
            exactCity,
            exactDistrict,
            addressMatch,
            neighborhoodMatch,
            type: place.result_type,
            reasons
          })
        );

        if (reasons.length) continue;

        console.info(
          "[geocode] accepted",
          query.precision
        );

        return Response.json({
          latitude: place.lat,
          longitude: place.lon,
          precision: query.precision
        });
      }
    }

    console.info("[geocode] no accepted result");

    return Response.json({
      latitude: null,
      longitude: null,
      precision: null
    });

  } catch {
    console.error("[geocode] unexpected failure");

    return Response.json(
      { error: "Geocoding failed" },
      { status: 503 }
    );
  }
});
