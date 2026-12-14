# FRZ Buffer Finder

A free utility for MetaTrader 4 and MetaTrader 5 that shows every buffer of any custom indicator, so you can see which buffer holds the buy and sell signals before you automate the indicator or read it from an EA.

![FRZ Buffer Finder panel](docs/screenshot.jpg)

## What it does
- Type the indicator's name (as in the Navigator, with its subfolder) and it loads the indicator in the background.
- A panel on the chart lists one row per buffer: its number, its type (Line, Signal/Arrow, Partial or Empty), the value under your mouse, the values on bars 0 to 4 and the last bar where it was set.
- It scans the last 500 bars to classify each buffer, counts arrow objects on the chart, and can save all values to a CSV file.
- It only reads values. It does not trade and does not change your chart.

## Install
Copy the .mq4 (MT4) or .mq5 (MT5) file into the Indicators folder of your terminal's data folder, compile it in MetaEditor (F7) and attach it to a chart. Or download the ready-compiled version from https://www.frzsoftware.com/product/frz-buffer-finder/

## Learn more
How to turn any MT4/MT5 indicator into an EA without coding: https://www.frzsoftware.com/indicator-to-ea-without-coding/

## Licence
MIT. Trading involves risk; this tool is not investment advice.
