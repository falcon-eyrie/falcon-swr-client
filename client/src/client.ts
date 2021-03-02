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
    url: string;
    socket: WebSocket;
    timeout: number;
    pingTimeout?: number;
    heartbeatTimer?: number;
    id: number;
    onmessage: MessageHandler;
    onerror: ErrorHandler;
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
        sendMessage(connection, JSON.stringify({ category: 'ping' }));
        heartbeat(connection);
    }
};

const setupSocket = (connection: ClientConnection): ClientConnection => {
    const reconnect = () => {
        console.info('Trying to re-establish connection...');
        connection.socket = new WebSocket(connection.url);
        setupSocket(connection);
    };

    const handleOpen = () => {
        console.info('Connected to the bridge');
        connection.heartbeatTimer = setInterval(ping, FALCON_BRIDGE_HEARTBEAT, connection);
        ping(connection);
    };

    const handleMessage = (event: WebSocketEventMap['message']) => {
        const data = JSON.parse(event.data);
        const message: FalconMessage | string = messageDecoder(data);
        console.log('Message:', JSON.stringify(message), data);
        if (typeof message === 'string') {
            connection.onerror(message, true);
        } else if (message.type === 'pong') {
            clearTimeout(connection.pingTimeout);
            connection.onmessage(statusMessage('Bridge', true, ''));
        } else {
            connection.onmessage(message);
        }
    };

    const handleError = () => {
        connection.socket.close();
        connection.onerror('disconnected', false);
    };

    const handleClose = () => {
        clearInterval(connection.heartbeatTimer);
        clearTimeout(connection.pingTimeout);

        console.info('[WS CLOSED]');
        setTimeout(() => {
            reconnect();
        }, connection.timeout);
    };

    connection.socket.addEventListener('open', handleOpen);
    connection.socket.addEventListener('close', handleClose);
    connection.socket.addEventListener('error', handleError);
    connection.socket.addEventListener('message', handleMessage);

    return connection;
};

export const connectToBridge = (
    url: string,
    timeout: number,
    onmessage: MessageHandler,
    onerror: ErrorHandler,
): ClientConnection => {
    const connection: ClientConnection = {
        url,
        socket: new WebSocket(url),
        timeout,
        pingTimeout: undefined,
        heartbeatTimer: undefined,
        reconnectTimer: undefined,
        id: Math.random(),
        onmessage,
        onerror,
    };

    return setupSocket(connection);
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

/**
 * A buffer for temporarily storing messages that could not be sent.
 */
const messageBuffer: Array<string> = [];

export const sendMessage = (client: ClientConnection, message: string): void => {
    if (client.socket.readyState === WebSocket.OPEN) {
        while (messageBuffer.length) {
            const oldMessage: string | undefined = messageBuffer.shift();
            if (oldMessage !== undefined) {
                console.log('Sending buffered message to bridge: ', oldMessage);
                client.socket.send(oldMessage);
            }
        }

        console.log(`Sending message to bridge: ${message}`, client.id);
        client.socket.send(message);
    } else {
        messageBuffer.push(message);
        console.error('Buffering a message:', message, client.socket.readyState, client.id);
    }
};
