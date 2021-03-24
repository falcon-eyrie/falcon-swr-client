import Chart from 'chart.js';
import 'chartjs-plugin-zoom';
import 'chartjs-plugin-streaming';
import moment from 'moment';

import { FalconSignal } from './client';

export const chartdata: { [key: string]: EventPlot } = {};

class EventPlot extends HTMLElement {
    chart: Chart | undefined = undefined;
    name = '';
    starttime: moment.Moment | undefined = undefined;
    readonly shadow: ShadowRoot;
    readonly canvas: HTMLCanvasElement;
    readonly container: HTMLDivElement;

    constructor() {
        super();

        this.shadow = this.attachShadow({ mode: 'open' });
        this.canvas = document.createElement('canvas');
        this.container = document.createElement('div');
        this.container.style.width = '100%';
        this.container.style.height = '100%';
        this.container.appendChild(this.canvas);
        this.shadow.appendChild(this.container);
    }

    pause(): void {
        if (this.chart && this.chart.options.plugins) {
            this.chart.options.plugins.streaming.pause = !this.chart.options.plugins.streaming.pause;
        }
    }

    refresh(): void {
        if (this.chart && this.chart.data.datasets) {
            this.chart.data.datasets[0].data = [];
            this.chart.data.datasets[1].data = [];
            this.chart.update();
        }
    }

    pushData(toadd: FalconSignal[]): void {
        if (this.starttime === undefined) {
            this.starttime = moment().subtract(toadd[0].timestamp / 1000, 'ms');
        }

        if (this.chart && this.chart.options.plugins && this.chart.data.datasets) {
            const stats = toadd.map((event: FalconSignal) => {
                return {
                    x: moment(this.starttime).add(event.timestamp / 1000, 'ms'),
                    y: event.signal,
                };
            });
            const thresholds = toadd.map((event: FalconSignal) => {
                return {
                    x: moment(this.starttime).add(event.timestamp / 1000, 'ms'),
                    y: event.threshold,
                };
            });

            this.chart.options.plugins.streaming.delay = moment().diff(thresholds[thresholds.length - 1].x);

            Array.prototype.push.apply(this.chart.data.datasets[0].data, stats);
            Array.prototype.push.apply(this.chart.data.datasets[1].data, thresholds);

            // @ts-expect-error: 'preservation' is added by the streaming plugin, so it's not on the default type.
            this.chart.update({ preservation: true });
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
                    scales: {
                        xAxes: [
                            {
                                type: 'realtime',
                            },
                        ],
                    },
                    plugins: {
                        zoom: {
                            pan: {
                                enabled: true,
                                speed: 1,
                                mode: 'x',
                                rangeMin: {
                                    x: null,
                                },
                                rangeMax: {
                                    x: null,
                                },
                            },
                            zoom: {
                                enabled: true,
                                mode: 'x',
                                rangeMin: {
                                    x: null,
                                },
                                rangeMax: {
                                    x: null,
                                },
                            },
                        },
                        streaming: {
                            duration: 30000,
                            ttl: 720000,
                            frameRate: 3,
                        },
                    },
                },
            });

            this.name = this.getAttribute('name') || '';
            chartdata[this.name] = this;
            console.log(`Registered plot: ${this.name}`);
        }
    }

    chartData() {
        return {
            labels: [],
            datasets: [
                {
                    label: 'Statistics',
                    backgroundColor: '#fff0',
                    borderColor: 'darkGreen',
                    pointRadius: 0,
                    lineTension: 0,
                    data: [],
                },
                {
                    label: 'Threshold',
                    backgroundColor: '#fff0',
                    borderColor: 'red',
                    pointRadius: 0,
                    linetension: 0,
                    data: [],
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
