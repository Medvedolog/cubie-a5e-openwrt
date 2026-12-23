// SPDX-License-Identifier: GPL-2.0-only
'use strict';
'require baseclass';
'require rpc';
'require poll';

var status = rpc.declare({ object: 'luci.a5e-board', method: 'status' });

function cell(label, value) {
	return E('tr', { 'class': 'tr' }, [
		E('td', { 'class': 'td left', 'width': '38%' }, [ label ]),
		E('td', { 'class': 'td left' }, [ value ])
	]);
}

function fmtFreq(khz) {
	return Number.isInteger(khz) && khz > 0 ? _('%.3f MHz').format(khz / 1000) : _('Unavailable');
}

const CPU_FIELDS = [ 'user', 'nice', 'system', 'idle', 'iowait', 'irq', 'softirq', 'steal' ];
const CPU_HISTORY = 60;

function cpuUsage(previous, current) {
	var delta = CPU_FIELDS.map(function(field) {
		return Math.max(0, current[field] - (previous[field] || 0));
	});
	var total = delta.reduce(function(sum, value) { return sum + value; }, 0);

	if (total <= 0)
		return null;

	return Math.max(0, Math.min(100,
		100 * (total - delta[3] - delta[4]) / total));
}

function cpuLabel(id) {
	return id === 'cpu' ? _('Total') : _('CPU %d').format(parseInt(id.substring(3), 10));
}

return baseclass.extend({
	title: _('Board'),

	load: function() {
		return L.resolveDefault(status(), null);
	},

	makeCpuRow: function(stat) {
		var fill = E('div', { 'style': 'width:0%' });
		var bar = E('div', { 'class': 'cbi-progressbar', 'title': _('Waiting for CPU sample') }, [ fill ]);
		var percent = E('span', {}, [ '—' ]);
		var history = E('div', {
			'style': 'display:flex;align-items:flex-end;gap:1px;height:20px;min-width:120px',
			'title': _('Rolling 5-minute history, sampled every 5 seconds')
		});
		var node = E('tr', { 'class': 'tr' }, [
			E('td', { 'class': 'td left', 'width': '12%' }, [ cpuLabel(stat.id) ]),
			E('td', { 'class': 'td left', 'width': '42%' }, [ bar ]),
			E('td', { 'class': 'td left', 'width': '8%' }, [ percent ]),
			E('td', { 'class': 'td left' }, [ history ])
		]);

		return { node: node, fill: fill, bar: bar, percent: percent, history: history };
	},

	updateCpu: function(cpus) {
		if (!Array.isArray(cpus))
			return;

		var seen = {};
		cpus.forEach(function(cpu) {
			if (!cpu || typeof cpu.id !== 'string')
				return;

			var values = CPU_FIELDS.map(function(field) { return cpu[field]; });
			if (!values.every(Number.isSafeInteger) || !/^(cpu|cpu[0-7])$/.test(cpu.id))
				return;

			seen[cpu.id] = true;
			var previous = this.cpuPrevious[cpu.id];
			this.cpuPrevious[cpu.id] = cpu;

			if (!previous)
				return;

			var busy = cpuUsage(previous, cpu);
			if (busy == null)
				return;

			var row = this.cpuRows[cpu.id];
			if (!row)
				return;

			var rounded = Math.round(busy);
			row.fill.style.width = busy.toFixed(1) + '%';
			row.bar.title = _('CPU load: %d%%').format(rounded);
			row.percent.textContent = rounded + '%';

			var height = Math.max(1, Math.round(busy / 100 * 18));
			row.history.appendChild(E('span', {
				'style': 'display:block;flex:0 0 2px;height:%dpx;background:currentColor;opacity:0.55'.format(height),
				'title': '%.1f%%'.format(busy)
			}));
			while (row.history.children.length > CPU_HISTORY)
				row.history.removeChild(row.history.firstChild);
		}, this);
	},

	render: function(data) {
		if (!data)
			return E('p', {}, [ _('Board status is unavailable.') ]);

		var sensors = data.temperatures || [], policies = data.policies || [], rows = [];
		sensors.forEach(function(s) {
			if (!Number.isInteger(s.millidegrees))
				return;
			var name = s.label || s.id;
			if (s.source && s.source !== 'thermal')
				name = s.source + ' · ' + name;
			rows.push(cell(_('Temperature') + ': ' + name,
				_('%.1f °C').format(s.millidegrees / 1000)));
		});
		if (!rows.length)
			rows.push(cell(_('Temperature'), _('No kernel temperature sensors reported')));
		policies.forEach(function(p) {
			var label = _('CPU frequency') + ' (' + p.id + ')',
			    value = [ fmtFreq(p.current) ];
			if (Number.isInteger(p.min) && Number.isInteger(p.max))
				value.push(fmtFreq(p.min) + ' – ' + fmtFreq(p.max));
			if (p.governor)
				value.push(p.governor);
			rows.push(cell(label, value.join(' · ')));
		});
		if (!policies.length)
			rows.push(cell(_('CPU frequency'), _('The kernel does not expose CPU frequency policies')));

		this.cpuPrevious = {};
		this.cpuRows = {};
		var cpuStats = Array.isArray(data.cpus) ? data.cpus.slice() : [];
		cpuStats.sort(function(a, b) {
			return a.id === 'cpu' ? -1 : b.id === 'cpu' ? 1 :
				parseInt(a.id.substring(3), 10) - parseInt(b.id.substring(3), 10);
		});
		var cpuRows = cpuStats.map(function(stat) {
			var row = this.makeCpuRow(stat);
			this.cpuRows[stat.id] = row;
			return row.node;
		}, this);

		var cpuTable = cpuRows.length ?
			E('table', { 'class': 'table' }, [
				E('tr', { 'class': 'tr' }, [
					E('th', { 'class': 'th left' }, [ _('CPU') ]),
					E('th', { 'class': 'th left' }, [ _('Load') ]),
					E('th', { 'class': 'th left' }, [ '%' ]),
					E('th', { 'class': 'th left' }, [ _('Last 5 minutes') ])
				])
			].concat(cpuRows)) :
			E('p', {}, [ _('Per-core CPU counters are unavailable.') ]);

		this.updateCpu(cpuStats);
		this._pollFn = L.bind(function() {
			return L.resolveDefault(status(), null).then(L.bind(function(next) {
				if (next)
					this.updateCpu(next.cpus || []);
			}, this));
		}, this);
		poll.add(this._pollFn, 5);

		return E('div', {}, [
			E('table', { 'class': 'table' }, rows),
			E('h4', {}, [ _('CPU utilization') ]),
			E('p', { 'class': 'cbi-section-descr' }, [
				_('Per-core load in percent; history is kept in this page for up to five minutes.')
			]),
			cpuTable
		]);
	},

	unload: function() {
		if (this._pollFn) {
			poll.remove(this._pollFn);
			this._pollFn = null;
		}
	}
});
