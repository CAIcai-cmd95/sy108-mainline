'use strict';
'require view';
'require form';
'require fs';
'require uci';
'require ui';

function runStatus(out) {
	return fs.exec('/usr/sbin/sy108-usbhost', [ 'status' ]).then(function (r) {
		out.textContent = (r.stdout || '') + (r.stderr || '');
	}).catch(function (e) {
		out.textContent = '执行失败: ' + e;
	});
}

return view.extend({
	load: function () {
		return uci.load('sy108usbhost');
	},

	render: function () {
		var m = new form.Map('sy108usbhost', _('USB Host'),
			_('UDX710 的 21400000 控制器在支持 host 的 boot 镜像下会提供 USB 根集线器；29100000 一直跑 NCM，互不影响。默认关闭时本页不做任何改动。注意：板上 3.0 口没有 5V 输出，外设需自供电。'));

		var s = m.section(form.NamedSection, 'main', 'main');
		s.anonymous = true;

		var o = s.option(form.Flag, 'enabled', _('启用 Host 侧配置'),
			_('关闭时不碰硬件状态；打开后仅检测外设并拉起 host 侧网卡接口。'));
		o.rmempty = false;

		o = s.option(form.Value, 'usb_if', _('Host 侧接口名'));
		o.default = 'usb0';
		o.depends('enabled', '1');

		o = s.option(form.Value, 'timeout', _('等待设备出现的秒数'));
		o.datatype = 'range(1,120)';
		o.default = '15';
		o.depends('enabled', '1');

		o = s.option(form.Flag, 'prefer_usb', _('拿到地址后把默认路由指向 Host 网卡'));
		o.default = '0';
		o.depends('enabled', '1');

		var out = E('pre', {
			style: 'margin:0;padding:8px;background:#f5f5f5;border:1px solid #ddd;white-space:pre-wrap;font-size:12px;'
		}, '');

		var btnStatus = E('button', { class: 'btn cbi-button' }, _('刷新状态'));
		btnStatus.addEventListener('click', function (ev) {
			ev.preventDefault();
			runStatus(out);
			return false;
		});

		var btnApply = E('button', { class: 'btn cbi-button cbi-button-apply' }, _('保存并应用'));
		btnApply.addEventListener('click', function (ev) {
			ev.preventDefault();
			return uci.save().then(function () {
				return uci.apply();
			}).then(function () {
				return fs.exec('/etc/init.d/sy108usbhost', [ 'restart' ]);
			}).then(function () {
				ui.addNotification(null, E('p', {}, _('已应用，状态如下')));
				return runStatus(out);
			}).catch(function (e) {
				ui.addNotification(null, E('p', {}, _('应用失败：') + e), 'danger');
			});
		});

		return m.render().then(function (node) {
			runStatus(out);
			return E('div', {}, [
				node,
				E('div', { class: 'cbi-section' }, [
					E('h3', {}, _('操作')),
					E('div', { class: 'cbi-button-row' }, [ btnApply, ' ', btnStatus ]),
					out
				])
			]);
		});
	}
});
