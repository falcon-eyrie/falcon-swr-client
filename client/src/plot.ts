/**
 * A [Custom](https://developer.mozilla.org/en-US/docs/Web/Web_Components)
 * [Element](https://html.spec.whatwg.org/multipage/custom-elements.html)
 * wrapping a [TimeChart](https://huww98.github.io/TimeChart/) HTMLCanvas chart.
 *
 * Plots `FalconSignal` data where `timestamp` is the x-axis, `signal` and
 * `threshold` channels are displayed on the y-axis.
 */

import TimeChart from 'timechart';
import { scaleUtc } from 'd3-scale';

import { FalconSignal } from './client';

/** Mapping of chart names to plots. */
export const chartdata: { [key: string]: EventPlot } = {};

/**
 * The time-series chart wrapper.
 * See: https://developer.mozilla.org/en-US/docs/Web/Web_Components/Using_custom_elements
 */
class EventPlot extends HTMLElement {
    chart: TimeChart | undefined = undefined;
    name = '';
    readonly shadow: ShadowRoot;
    readonly container: HTMLDivElement;

    constructor() {
        super();

        this.shadow = this.attachShadow({ mode: 'open' });
        this.container = document.createElement('div');
        this.container.style.width = '100%';
        this.container.style.height = '100%';
        this.shadow.appendChild(this.container);
    }

    /**
     * Prompt the canvas to be resized.
     *
     * @remarks
     * This happens automatically if the browser window is resized.
     * This should be manually called in response to internal layout changes.
     * The delay is added because Elm updated the virtual DOM before the change
     * is reflected in the browser DOM which results in the resize not happening
     * (TimeChart can only see the "old" layout).
     * With the timeout delay Elm can adjust the virtual DOM and request a resize
     * here immediately.
     */
    resize(): void {
        setTimeout(() => {
            this.chart?.onResize();
        }, 500);
    }

    /** Remove all data in the chart. Clear the display. */
    clear(): void {
        if (this.chart) {
            this.chart.dispose();
            this.chart = this.createChart();
        }
    }

    /** Follow incoming data in real time. */
    reset(): void {
        if (this.chart) {
            this.chart.options.realTime = true;
            this.chart.update();
        }
    }

    /** Add data to the plot. */
    pushData(toadd: FalconSignal[]): void {
        if (this.chart) {
            const stats = toadd.map((event: FalconSignal) => {
                return {
                    x: event.subdata.timestamp / 1000,
                    y: event.subdata.signal[0],
                };
            });
            const thresholds = toadd.map((event: FalconSignal) => {
                return {
                    x: event.subdata.timestamp / 1000,
                    y: event.subdata.signal[1],
                };
            });

            if (this.chart.options.series[0].data.length > 500_000) {
                this.chart.dispose();
                this.chart = this.createChart(
                    this.chart.options.series[0].data.slice(300_000),
                    this.chart.options.series[1].data.slice(300_000),
                );
            }

            Array.prototype.push.apply(this.chart.options.series[0].data, stats);
            Array.prototype.push.apply(this.chart.options.series[1].data, thresholds);
            console.log(`Now plotting ${this.chart.options.series[0].data.length} data points.`);

            this.chart.update();
        }
    }

    // Called when this custom element is inserted into the DOM.
    connectedCallback() {
        this.chart = this.createChart();

        this.name = this.getAttribute('name') || '';
        chartdata[this.name] = this;
        console.log(`Registered plot: ${this.name}`);
    }

    createChart(stats?: [{ x: number; y: number }], thresholds?: [{ x: number; y: number }]): TimeChart {
        return new TimeChart(this.container, {
            realTime: true,
            series: [
                { name: 'Statistics', color: 'darkGreen', data: stats || [] },
                { name: 'Threshold', color: 'red', data: thresholds || [] },
            ],
            zoom: {
                x: {
                    autoRange: true,
                    minDomainExtent: 10,
                },
                y: {
                    autoRange: true,
                },
            },
            xRange: {
                min: 0,
                max: 10000,
            },
            xScaleType: scaleUtc,
        });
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
