import Chart from 'chart.js';
import zoomPlugin from 'chartjs-plugin-zoom';

import { FalconSignal } from './client';

type PushDataFn = (events: FalconSignal[]) => void;

const MAX_DISPLAYED_EVENTS = 50000;

export const chartdata: { [key: string]: PushDataFn } = {};

class EventPlot extends HTMLElement {
    events: FalconSignal[] = [];
    chart: Chart | undefined = undefined;
    name = '';
    readonly shadow: ShadowRoot;
    readonly canvas: HTMLCanvasElement;
    readonly container: HTMLDivElement;

    constructor() {
        super();

        Chart.plugins.register(zoomPlugin);

        this.shadow = this.attachShadow({ mode: 'open' });
        this.canvas = document.createElement('canvas');
        this.container = document.createElement('div');
        this.container.style.width = '100%';
        this.container.style.height = '100%';
        this.container.appendChild(this.canvas);
        this.shadow.appendChild(this.container);
    }

    pushData(toadd: FalconSignal[]): void {
        if (this.events.length + toadd.length > MAX_DISPLAYED_EVENTS) {
            this.events = this.events.slice(MAX_DISPLAYED_EVENTS - toadd.length).concat(toadd);
        } else {
            this.events = this.events.concat(toadd);
        }

        if (this.chart) {
            this.chart.stop();
            this.chart.data = this.chartData();

            this.chart.update({ duration: 0 });
        }
    }

    connectedCallback() {
        const ctx = this.canvas.getContext('2d');
        if (ctx) {
            this.chart = new Chart(ctx, {
                type: 'line',
                data: this.chartData(),
                options: {
                    responsive: true,
                    maintainAspectRatio: false,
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
                                speed: 1,
                                mode: 'x',
                            },
                            zoom: {
                                enabled: true,
                                speed: 100,
                                mode: 'x',
                            },
                        },
                    },
                },
            });

            this.name = this.getAttribute('name') || '';
            chartdata[this.name] = this.pushData.bind(this);
            console.log(`Registered plot: ${this.name}`);
        }
    }

    chartData() {
        return {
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
    }

    disconnectedCallback() {
        delete chartdata[this.name];
    }

    attributeChangedCallback(attr: string, oldVal: string, newVal: string) {
        if (attr === 'name') {
            if (oldVal in chartdata) {
                chartdata[newVal] = chartdata[oldVal];
                delete chartdata[oldVal];
            }
            this.name = newVal;
            this.canvas.setAttribute('name', newVal);
        } else {
            console.log('attr', attr, newVal);
        }
    }
}

declare global {
    interface HTMLElementTagNameMap {
        'event-plot': EventPlot;
    }
}

customElements.define('event-plot', EventPlot);
