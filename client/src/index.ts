import { Elm } from './Main.elm';

import * as Client from './client';
import { FALCON_BRIDGE_URL, FALCON_BRIDGE_CONNECTION_TIMEOUT } from './constants';
import { chartdata } from './plot';

const app = Elm.Main.init({
    node: document.querySelector('main'),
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
            app.ports.receiveMessage.send(message);
            break;

        case 'events':
            if (chartdata[message.message.target] !== undefined) {
                chartdata[message.message.target](message.message.events);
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
    Client.sendMessage(connection, message);
});
