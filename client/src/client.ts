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
    type: 'Log';
    message: FalconLog;
};

export type FalconMessageEvents = {
    type: 'Events';
    message: FalconEvents;
};

export type FalconMessageResponse = {
    type: 'Response';
    message: FalconResponse;
};

export type FalconMessageStatus = {
    type: 'Status';
    actor: 'Bridge' | 'Falcon';
    connected: boolean;
    message: string;
};

// WARNING: These must be kept manually consistent!
const _ALL_MESSAGE_TYPES: string[] = ['Log', 'Events', 'Response', 'Status'];
const ALL_MESSAGE_TYPES = ['Log', 'Events', 'Response', 'Status'] as const;
export type FalconMessageType = typeof ALL_MESSAGE_TYPES[number];

export type FalconMessage = FalconMessageLog | FalconMessageEvents | FalconMessageResponse | FalconMessageStatus;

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
    console.log('[HEARTBEAT]');
    const pingMessage = {
        category: 'Ping',
        args: [],
    };

    if (connection.socket.readyState === connection.socket.OPEN) {
        connection.socket.send(JSON.stringify(pingMessage));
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
        if (event.data === 'pong') {
            clearTimeout(connection.pingTimeout);
            onmessage(statusMessage('Bridge', true, ''));
        } else {
            const data = JSON.parse(event.data);
            const message: FalconMessage | string = messageDecoder(data);
            console.log('Message:', JSON.stringify(message), data);
            if (typeof message === 'string') {
                onerror(message, true);
            } else {
                onmessage(message);
            }
        }
    });

    return connection;
};

const messageDecoder = (data: unknown): FalconMessage | string => {
    if (data !== null && data !== undefined) {
        const keys = Object.keys(data as Record<string, unknown>);
        if (keys.length === 1 && _ALL_MESSAGE_TYPES.includes(keys[0])) {
            switch (keys[0]) {
                case 'Log':
                    return {
                        type: 'Log',
                        message: (data as any).Log as FalconLog,
                    };
                case 'Events':
                    return {
                        type: 'Events',
                        message: (data as any).Events as FalconEvents,
                    };
                case 'Response':
                    return {
                        type: 'Response',
                        message: (data as any).Response as FalconResponse,
                    };
            }
        }
    }

    return 'Cannot decode message';
};

export const sendMessage = (client: ClientConnection, message: string[]): void => {
    if (client.socket.readyState === WebSocket.OPEN) {
        client.socket.send(JSON.stringify(message));
    } else {
        console.error('Dropping a message:', message);
    }
};
