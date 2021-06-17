/**
 * A [Custom](https://developer.mozilla.org/en-US/docs/Web/Web_Components)
 * [Element](https://html.spec.whatwg.org/multipage/custom-elements.html)
 * wrapping a [TimeChart](https://huww98.github.io/TimeChart/) HTMLCanvas chart.
 *
 * Plots `FalconSignal` data where `timestamp` is the x-axis, `signal` and
 * `threshold` channels are displayed on the y-axis.
 */
import TimeChart from 'timechart/dist/lib/core';
import { lineChart } from 'timechart/dist/lib/plugins/lineChart';
import { d3Axis } from 'timechart/dist/lib/plugins/d3Axis';
import { legend } from 'timechart/dist/lib/plugins/legend';
import { crosshair } from 'timechart/dist/lib/plugins/crosshair';
import { nearestPoint } from 'timechart/dist/lib/plugins/nearestPoint';
import { TimeChartZoomPlugin } from 'timechart/dist/lib/plugins/chartZoom';
import { EventsPlugin } from 'timechart/dist/lib/plugins_extra/events'

import { scaleUtc } from 'd3-scale';

import { FalconSignal, FalconEvent } from './client';

/** Mapping of chart names to plots. */
export const chartdata: { [key: string]: EventPlot } = {};

/**
 * The time-series chart wrapper.
 * See: https://developer.mozilla.org/en-US/docs/Web/Web_Components/Using_custom_elements
 */
class EventPlot extends HTMLElement {
    chart_hippo: TimeChart | undefined = undefined;
    chart_cortex: TimeChart | undefined = undefined;
    name = '';
    readonly shadow: ShadowRoot;
    readonly container1: HTMLDivElement;
    readonly container2: HTMLDivElement;

    constructor() {
        super();

        this.shadow = this.attachShadow({ mode: 'open' });
        this.container1 = document.createElement('div');
        this.container1.style.width = '100%';
        this.container1.style.height = '50%';
        
        this.container2 = document.createElement('div');
        this.container2.style.width = '100%';
        this.container2.style.height = '50%';
        this.shadow.appendChild(this.container1);
        this.shadow.appendChild(this.container2);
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
            this.chart_hippo?.onResize();
            this.chart_cortex?.onResize();
        }, 500);
    }

    /** Remove all data in the chart. Clear the display. */
    clear(): void {
        if (this.chart_hippo) {
            this.chart_hippo.dispose();
            this.chart_hippo = this.createChart_hippo();
        }
        if (this.chart_cortex) {
            this.chart_cortex.dispose();
            this.chart_cortex = this.createChart_cortex();
        }
    }

    /** Follow incoming data in real time. */
    reset(): void {
        if (this.chart_hippo) {
            this.chart_hippo.options.realTime = true;
            this.chart_hippo.update();
        }
        if (this.chart_cortex) {
            this.chart_cortex.options.realTime = true;
            this.chart_cortex.update();
        }
    }

    /** Add data to the plot. */
    pushData(toadd: FalconSignal[], type_graph: String): void {
            const stats = toadd.map((event: FalconSignal) => {
                return {
                    x: event.timestamp / 1000,
                    y: event.signal[0],
                };
            });
            const thresholds = toadd.map((event: FalconSignal) => {
                return {
                    x: event.timestamp / 1000,
                    y: event.signal[1],
                };
            });
            
            

            if(this.chart_hippo && type_graph == "HIPPOCAMPUS_detector"){
                if (this.chart_hippo.options.series[0].data.length > 500_000) {
                    this.chart_hippo.dispose();
                    this.chart_hippo = this.createChart_hippo(
                        this.chart_hippo.options.series[0].data.slice(300_000),
                        this.chart_hippo.options.series[1].data.slice(300_000),
                    );
                }

                Array.prototype.push.apply(this.chart_hippo.options.series[0].data, stats);
                Array.prototype.push.apply(this.chart_hippo.options.series[1].data, thresholds);
                console.log(`Now plotting ${this.chart_hippo.options.series[0].data.length} data points.`);

                this.chart_hippo.update();
            }
            
            if (this.chart_cortex && type_graph == "CORTEX_detector"){
                if (this.chart_cortex.options.series[0].data.length > 500_000) {
                    this.chart_cortex.dispose();
                    this.chart_cortex = this.createChart_hippo(
                        this.chart_cortex.options.series[0].data.slice(300_000),
                        this.chart_cortex.options.series[1].data.slice(300_000),
                    );
                }

                Array.prototype.push.apply(this.chart_cortex.options.series[0].data, stats);
                Array.prototype.push.apply(this.chart_cortex.options.series[1].data, thresholds);
                console.log(`Now plotting ${this.chart_cortex.options.series[0].data.length} data points.`);

                this.chart_cortex.update();
                
        }
    }
    
    pushEventData(toadd: FalconEvent[], type_graph: String): void {

        
        toadd.map((event: FalconEvent) => {
              console.log(`Now plotting ${event.name} in ${event.timestamp} from ${type_graph}.`);
                if(type_graph == "CORTEX_detector"){
                    Array.prototype.push.apply(this.chart_cortex.options.plugins.events.data, [{x: event.timestamp / 1000, name: event.name}]);
                } else if(type_graph == "stimulation_trigger"){
                     Array.prototype.push.apply(this.chart_hippo.options.plugins.events.data, [{x: event.timestamp / 1000, name: event.name}]);
                }
            });

            // `chart.plugins.events.data === events` is true here
       // this.chart_hippo.update();
        // if toadd[0].name == ripple && processor == HIPPOCAMPUS_detector: add a detected ripple on the cortex graph -- red (all detected ripple)
        // if toadd[0].name == ripple && processor == CORTEX_detector : add a detected ripple on the cortex graph     -- red (all detected ripple)
        
        // if toadd[0].name == r && processor == stimulation_trigger : add a ripple event on the hippocampus graph    -- yellow   (keeped ripple)
        // if toadd[0].name == d && processor == stimulation_trigger : add a stimulation event on the hippocampus graph -- blue  (stimulation)
        // if toadd[0].name == o && processor == stimulation_trigger : add a stimulation + ripple event on the hippocampus graph -- green (keeped ripple + stimulation
        
        // green or yellow are on top of red marker, remove red marker
        
        
        // Counter to display : 
        // Ripple detected : (red - (green + blue)) 
        // Delayed stimulation : (blue)
        // Ontime stimulation : (green)
        
    }

    
    // Called when this custom element is inserted into the DOM.
    connectedCallback() {
        this.chart_hippo = this.createChart_hippo();
        this.chart_cortex = this.createChart_cortex();
        this.name = this.getAttribute('name') || '';
        chartdata[this.name] = this;
        console.log(`Registered plot: ${this.name}`);
    }

    createChart_hippo(stats?: [{ x: number; y: number }], thresholds?: [{ x: number; y: number }]): TimeChart {
        return new TimeChart(
            this.container1, 
            {
              realTime: true,
              series: [
                    { name: 'Statistics output for the hippocampus part', color: 'darkGreen', data: stats || [] },
                    { name: 'Threshold output for the hippocampus part', color: 'red', data: thresholds || [] },
                    ],
                xRange: {
                    min: 0,
                    max: 10000,
                },
                xScaleType: scaleUtc,
                zoom:{ x: {autoRange: true,
                            minDomainExtent: 10,
                            },
                        y: {autoRange: true}
                },
              plugins: {
                lineChart,
                d3Axis,
                legend,
                crosshair,
                events: new EventsPlugin([]),
                zoom: new TimeChartZoomPlugin({
                    x: {autoRange: true,
                        minDomainExtent: 10,
                        },
                    y: {autoRange: true}
                }),
              }
            }
        );
    }
    
    createChart_cortex(stats?: [{ x: number; y: number }], thresholds?: [{ x: number; y: number }]): TimeChart {
        return new TimeChart(
            this.container2, 
            {
            realTime: true,
            series: [
                    { name: 'Statistics output for the cortex part', color: 'darkGreen', data: stats || [] },
                    { name: 'Threshold output for the cortex part', color: 'red', data: thresholds || [] },
                ],
            xRange: {
                    min: 0,
                    max: 10000,
                },
            xScaleType: scaleUtc,
            zoom:{ x: {autoRange: true,
                            minDomainExtent: 10,
                            },
                        y: {autoRange: true}
                },
            plugins: {
                lineChart,
                d3Axis,
                legend,
                crosshair,
                events: new EventsPlugin([]),
               }
            }
            
        );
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
