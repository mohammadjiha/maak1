/**
 * التصحيح اللازم لنسخة بيانات المحطة على طلب جديد، أو null إن طابقت.
 * موقع المحطة غير الصالح لا يُنسخ ولا يمسح ما في الطلب.
 */
function stationSnapshotPatch(order, station) {
  const patch = {};
  const name = station.name;
  if (typeof name === "string" && name && order.stationName !== name) {
    patch.stationName = name;
  }
  const loc = station.location;
  if (loc && Number.isFinite(loc.lat) && Number.isFinite(loc.lng)) {
    const cur = order.stationLocation;
    if (!cur || cur.lat !== loc.lat || cur.lng !== loc.lng) {
      patch.stationLocation = {lat: loc.lat, lng: loc.lng};
    }
  }
  return Object.keys(patch).length ? patch : null;
}

module.exports = {stationSnapshotPatch};
