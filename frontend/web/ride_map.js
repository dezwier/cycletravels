// The web app's ride map (lib/web_app/ride_map_view.dart): Mapbox GL JS, styled like the
// phone's map (lib/features/map/ride_line_style.dart). One map per page.
(function () {
  const SOURCE = 'rides';
  const LINE = 'rides-line';
  const SELECTED = 'rides-line-selected';
  const DEFAULT_COLOR = '#5E8B73';
  const BORDER = '#F2F7F4';
  const EMPTY = { type: 'FeatureCollection', features: [] };

  let map = null;
  let ready = false;
  let rides = EMPTY;
  let travelId = null;
  let selectedId = null;

  const color = ['coalesce', ['get', 'route_color'], DEFAULT_COLOR];

  function inTravel() {
    return travelId ? ['==', ['get', 'story_id'], travelId] : true;
  }

  function addLayers() {
    map.addSource(SOURCE, { type: 'geojson', data: rides, tolerance: 0.05 });
    const shared = {
      type: 'line',
      source: SOURCE,
      slot: 'top',
      layout: { 'line-cap': 'round', 'line-join': 'round' },
    };
    map.addLayer({
      ...shared,
      id: LINE,
      paint: {
        'line-color': color,
        'line-width': 3.5,
        'line-opacity': travelOpacity(),
        'line-border-width': 0.35,
        'line-border-color': BORDER,
        'line-emissive-strength': 1,
      },
    });
    map.addLayer({
      ...shared,
      id: SELECTED,
      filter: ['==', ['get', 'id'], selectedId || ''],
      paint: {
        'line-color': color,
        'line-width': 7,
        'line-opacity': 1,
        'line-border-width': 0.5,
        'line-border-color': BORDER,
        'line-emissive-strength': 1,
      },
    });
  }

  // Every ride stays on the map; outside the chosen travel they fade.
  function travelOpacity() {
    return travelId ? ['case', inTravel(), 0.92, 0.25] : 0.92;
  }

  function paint() {
    if (!ready) return;
    map.getSource(SOURCE).setData(rides);
    map.setPaintProperty(LINE, 'line-opacity', travelOpacity());
    map.setFilter(SELECTED, ['==', ['get', 'id'], selectedId || '']);
  }

  function rideAt(point) {
    const pad = 10;
    const box = [
      [point.x - pad, point.y - pad],
      [point.x + pad, point.y + pad],
    ];
    const hits = map.queryRenderedFeatures(box, { layers: [SELECTED, LINE] });
    return hits.length ? hits[0] : null;
  }

  window.cycleRideMap = {
    create(container, token, onRide, onEmpty) {
      if (map) map.remove();
      ready = false;
      mapboxgl.accessToken = token;
      map = new mapboxgl.Map({
        container,
        style: 'mapbox://styles/mapbox/standard',
        center: [4.0, 51.0],
        zoom: 4,
        minZoom: 1.5,
        maxZoom: 18,
        attributionControl: true,
      });
      map.addControl(new mapboxgl.NavigationControl({ showCompass: true }), 'bottom-right');
      map.on('style.load', () => {
        addLayers();
        ready = true;
        paint();
      });
      map.on('mousemove', (e) => {
        if (!ready) return;
        map.getCanvas().style.cursor = rideAt(e.point) ? 'pointer' : '';
      });
      map.on('click', (e) => {
        if (!ready) return;
        const hit = rideAt(e.point);
        if (hit) onRide(JSON.stringify(hit.properties));
        else onEmpty();
      });
      new ResizeObserver(() => map && map.resize()).observe(container);
    },

    setRides(json) {
      rides = JSON.parse(json);
      paint();
    },

    setTravel(id) {
      travelId = id || null;
      paint();
    },

    select(id) {
      selectedId = id || null;
      paint();
    },

    // [minLng, minLat, maxLng, maxLat]; padding in pixels, left for the side panel.
    fit(json, left) {
      if (!map) return;
      const b = JSON.parse(json);
      map.fitBounds(
        [
          [b[0], b[1]],
          [b[2], b[3]],
        ],
        { padding: { top: 80, bottom: 80, right: 60, left: left + 60 }, maxZoom: 13, duration: 900 },
      );
    },
  };
})();
