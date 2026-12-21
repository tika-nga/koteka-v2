/**
 * Koteka — internal report alerts via Google MailApp.
 * This standalone private Apps Script uses only mail-sending and HTTP access.
 * Never deploy this script as a public web app. Never store a Supabase service
 * role key here. In Project Settings > Script properties, add:
 * KOTEKA_ALERT_PULL_URL and KOTEKA_ALERT_PULL_SECRET.
 * Run checkKotekaConnection first; then add a five-minute time-driven trigger
 * for runKotekaAlerts only after the backend integration tests pass.
 */
function kotekaCall_(props, body) {
  const url = props.getProperty('KOTEKA_ALERT_PULL_URL');
  const secret = props.getProperty('KOTEKA_ALERT_PULL_SECRET');
  if (!url || !/^https:\/\/[a-z0-9-]+\.supabase\.co\/functions\/v1\/koteka-report-alert-pull$/.test(url) ||
      !secret || secret.length < 32) throw new Error('Configuration Koteka manquante');
  const response = UrlFetchApp.fetch(url, {
    method: 'post',
    contentType: 'application/json',
    headers: { Authorization: 'Bearer ' + secret },
    payload: JSON.stringify(body),
    followRedirects: false,
    muteHttpExceptions: true
  });
  const status = response.getResponseCode();
  if (status !== 200) throw new Error('Koteka HTTP ' + status);
  return JSON.parse(response.getContentText());
}

function kotekaCheckSender_(props) {
  const result = kotekaCall_(props, { action: 'health' });
  if (result.ok !== true || result.recipients !== 2 || typeof result.sender !== 'string' || !result.sender) {
    throw new Error('Configuration incomplète');
  }
  const account = Session.getEffectiveUser().getEmail();
  if (!account || account.trim().toLowerCase() !== result.sender.trim().toLowerCase()) {
    throw new Error('Le compte Google autorisé doit être le compte principal Koteka.');
  }
}

function checkKotekaConnection() {
  const props = PropertiesService.getScriptProperties();
  kotekaCheckSender_(props);
  console.info('Connexion Koteka valide. Aucun message envoyé.');
}

function runKotekaAlerts() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return;
  try {
    const props = PropertiesService.getScriptProperties();
    // Successful MailApp calls are recorded before acknowledging the queue.
    // If the server acknowledgment fails, a later job claim can acknowledge
    // without re-sending. These markers contain no email address or content.
    const all = props.getProperties();
    const now = Date.now();
    for (const [k, v] of Object.entries(all)) {
      if (k.startsWith('sent_') && now - Number(v) > 3 * 24 * 3600000) props.deleteProperty(k);
    }
    const remaining = MailApp.getRemainingDailyQuota();
    if (remaining < 1) {
      console.info('Quota quotidien atteint ; tâches conservées.');
      return;
    }
    kotekaCheckSender_(props);
    const result = kotekaCall_(props, { action: 'claim', limit: Math.min(remaining, 8) });
    if (!Array.isArray(result.jobs)) throw new Error('Réponse Koteka invalide');
    let accepted = 0, pending = 0;
    for (const job of result.jobs) {
      if (![1, 2].includes(job.slot)) throw new Error('Destinataire Koteka invalide');
      const key = 'sent_' + job.report_id + '_' + job.slot;
      let sent = !!props.getProperty(key);
      if (!sent) {
        try {
          MailApp.sendEmail({
            to: job.recipient,
            name: 'Koteka — Modération',
            subject: job.slot === 2 ? 'Koteka — Alerte à traiter' : 'Koteka — Nouveau signalement',
            body: job.slot === 2 ? [
              'Un signalement Koteka est à vérifier.',
              'Consultez votre boîte principale ou votre espace administrateur sécurisé.',
              'Référence : ' + job.report_id
            ].join('\n') : [
              'Un signalement nécessite votre attention.',
              '',
              'Référence : ' + job.report_id,
              'Type : ' + job.kind,
              'Motif : ' + job.reason,
              '',
              'Consultez la table de modération Koteka dans votre espace administrateur sécurisé.',
              'Aucun message privé ni identité ne figure dans cette alerte.'
            ].join('\n')
          });
          sent = true;
        } catch (_) {
          sent = false;
        }
        if (sent) props.setProperty(key, String(Date.now()));
      }
      try {
        const ack = kotekaCall_(props, {
          action: 'finish', report_id: job.report_id, slot: job.slot,
          token: job.token, success: sent
        });
        if (ack.ok !== true) throw new Error('Accusé de réception absent');
        if (sent) {
          props.deleteProperty(key);
          accepted++;
        } else pending++;
      } catch (_) {
        pending++;
      }
    }
    console.info('Koteka : ' + accepted + ' envoi(s) accepté(s), ' + pending + ' à revoir.');
  } finally {
    lock.releaseLock();
  }
}
