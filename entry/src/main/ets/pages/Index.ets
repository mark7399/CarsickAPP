import sensor from '@ohos.sensor';
import webSocket from '@ohos.net.webSocket';

const SERVER_IP: string = '192.168.31.63';
const WS_PORT: number = 8080;

class MotionStreamClient {
  private ws = webSocket.createWebSocket();
  private connected: boolean = false;
  private started: boolean = false;
  private endpoint: string = 'ws://' + SERVER_IP + ':' + WS_PORT;

  private emaX: number = 0;
  private emaY: number = 0;
  private emaZ: number = 0;
  private readonly emaAlpha: number = 0.22;

  private lastSentAt: number = 0;
  private readonly minSendGapMs: number = 25;
  private usingLinearSensor: boolean = false;

  private sensorCallback: (data: sensor.AccelerometerResponse) => void = (ret: sensor.AccelerometerResponse) => {
    const now = Date.now();
    if (now - this.lastSentAt < this.minSendGapMs) {
      return;
    }
    this.lastSentAt = now;

    this.emaX = this.emaAlpha * ret.x + (1 - this.emaAlpha) * this.emaX;
    this.emaY = this.emaAlpha * ret.y + (1 - this.emaAlpha) * this.emaY;
    this.emaZ = this.emaAlpha * ret.z + (1 - this.emaAlpha) * this.emaZ;

    if (!this.connected) {
      return;
    }

    const payload: string = JSON.stringify({
      t: now,
      x: this.emaX,
      y: this.emaY,
      z: this.emaZ,
    });

    this.ws.send(payload, (err) => {
      if (err) {
        console.error('[MotionStreamClient] send failed: ' + JSON.stringify(err));
      }
    });
  };

  constructor() {
    this.bindSocketEvents();
  }

  getEndpoint(): string {
    return this.endpoint;
  }

  private bindSocketEvents(): void {
    this.ws.on('open', (_err, _value) => {
      this.connected = true;
      console.info('[MotionStreamClient] websocket connected: ' + this.endpoint);
    });

    this.ws.on('close', (_err, value) => {
      this.connected = false;
      console.info('[MotionStreamClient] websocket closed: code=' + value.code + ', reason=' + value.reason);
    });

    this.ws.on('error', (err) => {
      this.connected = false;
      console.error('[MotionStreamClient] websocket error: ' + JSON.stringify(err));
    });
  }

  start(): void {
    this.connect();
    this.startSensor();
  }

  connect(): void {
    this.ws.connect(this.endpoint, (err) => {
      if (err) {
        this.connected = false;
        console.error('[MotionStreamClient] connect failed: ' + JSON.stringify(err));
        return;
      }
      this.connected = true;
    });
  }

  disconnect(): void {
    this.started = false;

    if (this.usingLinearSensor) {
      sensor.off(sensor.SensorId.LINEAR_ACCELEROMETER, this.sensorCallback);
    } else {
      sensor.off(sensor.SensorId.ACCELEROMETER, this.sensorCallback);
    }

    if (!this.connected) {
      return;
    }
    this.ws.close((_err) => {
      this.connected = false;
    });
  }

  startSensor(): void {
    if (this.started) {
      return;
    }
    this.started = true;

    try {
      this.usingLinearSensor = true;
      sensor.on(sensor.SensorId.LINEAR_ACCELEROMETER, this.sensorCallback, { interval: 20 });
      console.info('[MotionStreamClient] using LINEAR_ACCELEROMETER');
      return;
    } catch (err) {
      console.error('[MotionStreamClient] linear sensor unavailable, fallback: ' + JSON.stringify(err));
    }

    try {
      this.usingLinearSensor = false;
      sensor.on(sensor.SensorId.ACCELEROMETER, this.sensorCallback, { interval: 20 });
      console.info('[MotionStreamClient] using ACCELEROMETER');
    } catch (err) {
      console.error('[MotionStreamClient] sensor subscribe failed: ' + JSON.stringify(err));
    }
  }
}

@Entry
@Component
struct Index {
  private client: MotionStreamClient = new MotionStreamClient();

  build() {
    Column({ space: 8 }) {
      Text('Motion Sync Running')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)

      Text('Endpoint: ' + this.client.getEndpoint())
        .fontSize(13)

      Text('Auto connect enabled')
        .fontSize(13)
    }
    .padding(20)
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  aboutToAppear(): void {
    this.client.start();
  }

  aboutToDisappear(): void {
    this.client.disconnect();
  }
}
