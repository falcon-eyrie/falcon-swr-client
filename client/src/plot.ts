import Chart from 'chart.js';
import { LitElement, html, customElement } from 'lit-element';

import { FalconSignal } from './client';

type PushDataFn = (events: FalconSignal[]) => void;

const MAX_DISPLAYED_EVENTS = 50000;

@customElement('event-plot')
class EventPlot extends LitElement {
    events: FalconSignal[] = [];
    chart: Chart | undefined = undefined;
    name = '';

    constructor() {
        super();
    }

    get properties() {
        return {
            name: { type: String },
        };
    }

    pushData(toadd: FalconSignal[]): void {
        if (this.events.length + toadd.length > MAX_DISPLAYED_EVENTS) {
            this.events = this.events.slice(toadd.length).concat(toadd);
        } else {
            this.events.concat(toadd);
        }

        if (this.chart) {
            this.chart.stop();
            this.chart.data = {
                labels: this.events.map((event: FalconSignal): number => event.timestamp),
                datasets: [
                    {
                        label: 'Statistics',
                        backgroundColor: '#fff0',
                        borderColor: 'darkGreen',
                        pointRadius: 0,
                        data: this.events.map((event: FalconSignal): number => event.signal),
                    },
                    {
                        label: 'Threshold',
                        backgroundColor: '#fff0',
                        borderColor: 'red',
                        pointRadius: 0,
                        data: this.events.map((event: FalconSignal): number => event.threshold),
                    },
                ],
            };

            this.chart.update({ duration: 0 });
        }
    }

    render() {
        return html`<canvas id="${this.name}-canvas"></canvas>`;
    }

    connectedCallback() {
        this.updateComplete.then(() => {
            const canvas: HTMLCanvasElement | null | undefined = this.shadowRoot?.querySelector(
                `canvas#${this.name}-canvas`,
            );
            const ctx = canvas?.getContext('2d');
            if (ctx) {
                this.chart = new Chart(ctx, {
                    type: 'line',
                    data: {
                        labels: this.events.map((event: FalconSignal): number => event.timestamp),
                        datasets: [
                            {
                                label: 'Statistics',
                                backgroundColor: '#fff0',
                                borderColor: 'darkGreen',
                                pointRadius: 0,
                                data: this.events.map((event: FalconSignal): number => event.signal),
                            },
                            {
                                label: 'Threshold',
                                backgroundColor: '#fff0',
                                borderColor: 'red',
                                pointRadius: 0,
                                data: this.events.map((event: FalconSignal): number => event.threshold),
                            },
                        ],
                    },
                    options: {
                        responsive: true,
                        title: {
                            display: false,
                        },
                        animation: {
                            duration: 0,
                        },
                        plugins: {
                            zoom: {
                                pan: {
                                    enabled: true,
                                    mode: 'x',
                                },
                                zoom: {
                                    enabled: true,
                                    drag: true,
                                    mode: 'x',
                                },
                            },
                        },
                    },
                });

                chartdata[this.name] = this.pushData.bind(this);
            }
        });
    }

    disconnectedCallback() {
        delete chartdata[this.name];
    }
}

export const chartdata: { [key: string]: PushDataFn } = {};

declare global {
    interface HTMLElementTagNameMap {
        'event-plot': EventPlot;
    }
}
