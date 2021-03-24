import { Elm } from './Main.elm';

import * as Client from './client';
import { FALCON_BRIDGE_URL, FALCON_BRIDGE_CONNECTION_TIMEOUT } from './constants';
import { chartdata } from './plot';

const app = Elm.Main.init({
    node: document.querySelector('main'),
    flags: { width: window.innerWidth, height: window.innerHeight },
});

const errors: Client.ErrorHandler = (message: string, connected: boolean) => {
    app.ports.receiveMessage.send(Client.errorMessage(message, connected));
    console.error(`[ERROR]: ${message}`);
};

const messages: Client.MessageHandler = (message: Client.FalconMessage): void => {
    switch (message.type) {
        case 'log': /* Falls through */
        case 'response': /* Falls through */
        case 'ack': /* Falls through */
        case 'Status':
        case 'ui':
            app.ports.receiveMessage.send(message);
            break;

        case 'events':
            if (message.message.target in chartdata) {
                chartdata[message.message.target].pushData(message.message.events);
            } else {
                console.log(`[ERROR] unknown message target: ${message.message.target}`);
            }
            break;

        default:
            console.log(`[ERROR] unknown message type: ${message.type}`);
            break;
    }
};

const connection: Client.ClientConnection = Client.connectToBridge(
    FALCON_BRIDGE_URL,
    FALCON_BRIDGE_CONNECTION_TIMEOUT,
    messages,
    errors,
);

app.ports.sendMessage.subscribe((message: string[]) => {
    if (message[0] !== 'plot') {
        Client.sendMessage(connection, JSON.stringify(message));
    } else {
        switch (message[1]) {
            case 'pause':
                chartdata[message[2]].pause();
                break;
            case 'refresh':
                chartdata[message[2]].refresh();
                break;
        }
    }
});

window.addEventListener('resize', () => {
    const graphView: HTMLElement | null = document.getElementById('graph-view');
    if (graphView !== null) {
        const rect = graphView.getBoundingClientRect();
        messages(Client.uiMessage('graph-view', rect.x, rect.y, rect.width, rect.height));
    }
    messages(Client.uiMessage('window', 0, 0, window.innerWidth, window.innerHeight));
});
