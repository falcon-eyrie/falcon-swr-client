/**
 * These types are derived from those defined in
 * the falcon-bridge.
 */

import { FALCON_BRIDGE_HEARTBEAT, FALCON_BRIDGE_HEARTBEAT_TIMEOUT } from './constants';

export type FalconLog = {
    level: string;
    timestamp: number;
    message: string;
};

export type FalconSignal = {
    timestamp: number;
    signal: number;
    threshold: number;
};

export type FalconEvents = {
    target: string;
    events: Array<FalconSignal>;
};

export type FalconResponse = Array<Array<string>>;

export type FalconMessageLog = {
    type: 'log';
    message: FalconLog;
};

export type FalconMessageEvents = {
    type: 'events';
    message: FalconEvents;
};

export type FalconMessageResponse = {
    type: 'response';
    message: FalconResponse;
};

export type FalconMessagePong = {
    type: 'pong';
};

export type FalconMessageAck = {
    type: 'ack';
    message: string;
};

export type FalconMessageStatus = {
    type: 'Status';
    actor: 'Bridge' | 'Falcon';
    connected: boolean;
    message: string;
};

export type FalconMessageUi = {
    type: 'ui';
    element: string;
    x: number;
    y: number;
    width: number;
    height: number;
};

export type FalconMessageType = 'log' | 'events' | 'response' | 'pong' | 'ack' | 'Status' | 'ui';

export type FalconMessage =
    | FalconMessageLog
    | FalconMessageEvents
    | FalconMessageResponse
    | FalconMessagePong
    | FalconMessageAck
    | FalconMessageStatus
    | FalconMessageUi;

export type MessageHandler = (message: FalconMessage) => void;

export type ErrorHandler = (error: string, connected: boolean) => void;

export const statusMessage = (actor: 'Bridge' | 'Falcon', connected: boolean, message: string): FalconMessageStatus => {
    return {
        type: 'Status',
        actor,
        connected,
        message,
    };
};

export const errorMessage = (message: string, connected: boolean): FalconMessageStatus => {
    return statusMessage('Bridge', connected, message);
};

export const uiMessage = (element: string, x: number, y: number, width: number, height: number): FalconMessageUi => {
    return {
        type: 'ui',
        element,
        x,
        y,
        width,
        height,
    };
};

export type ClientConnection = {
    socket: WebSocket;
    pingTimeout?: number;
    heartbeatTimer?: number;
};

const heartbeat = (connection: ClientConnection): void => {
    clearTimeout(connection.pingTimeout);

    connection.pingTimeout = setTimeout(() => {
        console.log('[HEARTBEAT] waited too long: closing the socket');
        connection.socket.close();
    }, FALCON_BRIDGE_HEARTBEAT_TIMEOUT);
};

const ping = (connection: ClientConnection) => {
    if (connection.socket.readyState === connection.socket.OPEN) {
        connection.socket.send(JSON.stringify({ category: 'ping' }));
        heartbeat(connection);
    }
};

export const connectToBridge = (
    url: string,
    timeout: number,
    onmessage: MessageHandler,
    onerror: ErrorHandler,
): ClientConnection => {
    let connection: ClientConnection = {
        socket: new WebSocket(url),
        pingTimeout: undefined,
        heartbeatTimer: undefined,
    };

    connection.socket.addEventListener('open', () => {
        connection.heartbeatTimer = setInterval(ping, FALCON_BRIDGE_HEARTBEAT, connection);
        ping(connection);
    });

    connection.socket.addEventListener('close', () => {
        clearInterval(connection.heartbeatTimer);
        clearTimeout(connection.pingTimeout);
        console.info('[WS CLOSED]');
        setTimeout(() => {
            connection = connectToBridge(url, timeout, onmessage, onerror);
        }, timeout);
    });

    connection.socket.addEventListener('error', () => {
        connection.socket.close();

        onerror('disconnected', false);
    });

    connection.socket.addEventListener('message', (event: WebSocketEventMap['message']) => {
        const data = JSON.parse(event.data);
        const message: FalconMessage | string = messageDecoder(data);
        console.log('Message:', JSON.stringify(message), data);
        if (typeof message === 'string') {
            onerror(message, true);
        } else if (message.type === 'pong') {
            clearTimeout(connection.pingTimeout);
            onmessage(statusMessage('Bridge', true, ''));
        } else {
            onmessage(message);
        }
    });

    return connection;
};

// TODO: actual typing on `data`
const isFalconMessage = (data: unknown): data is { category: FalconMessageType; data?: any } => {
    return (data as { category: FalconMessageType; data?: any }).category !== undefined;
};

// TODO: This translation (category -> type, ...) is no longer necessary
// TODO: Use an `Either`/`Result` type here
const messageDecoder = (data: unknown): FalconMessage | string => {
    if (isFalconMessage(data)) {
        switch (data.category) {
            case 'log': /* falls through */
            case 'events': /* falls through */
            case 'response': /* falls through */
            case 'ack':
                return {
                    type: data.category,
                    message: data.data,
                };
            case 'pong':
                return {
                    type: data.category,
                };
            default:
                return `Cannot decode message: no category ${data.category}`;
        }
    }

    return 'Cannot decode message: key category does not exist';
};

export const sendMessage = (client: ClientConnection, message: string[]): void => {
    if (client.socket.readyState === WebSocket.OPEN) {
        console.log(`Sending message to bridge: ${JSON.stringify(message)}`);
        client.socket.send(JSON.stringify(message));
    } else {
        console.error('Dropping a message:', message);
    }
};
