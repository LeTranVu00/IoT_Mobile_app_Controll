// =====================================
// GLOBAL STATE
// =====================================

Map<String, bool> deviceStates = {

  // Bedroom
  "smarthome/bedroom/light1": false,
  "smarthome/bedroom/light2": false,

  // Living room
  "smarthome/livingroom/light1": false,

  // Kitchen
  "smarthome/kitchen/light1": false,

  // Outdoor
  "smarthome/outdoor/light1": false,
};

double temperature = 0;
double humidity = 0;

bool motionDetected = false;

double gasValue = 0;

double distance = 0;

double lightValue = 0;
