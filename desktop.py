"""Native Qt desktop receiver. No browser or HTTP server is launched."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import socket
import sys
import time

import qrcode
from PySide6.QtCore import Qt, QTimer, QUrl
from PySide6.QtGui import QColor, QDesktopServices, QIcon, QImage, QPainter, QPixmap
from PySide6.QtWidgets import (
    QApplication, QComboBox, QFormLayout, QHBoxLayout, QLabel, QMainWindow,
    QMessageBox, QPushButton, QSpinBox, QPlainTextEdit, QVBoxLayout, QWidget, QGroupBox,
)
from controller import ReceiverController


def qr_image(payload: str) -> QImage:
    qr = qrcode.QRCode(border=4, error_correction=qrcode.constants.ERROR_CORRECT_M)
    qr.add_data(payload)
    qr.make(fit=True)
    matrix = qr.get_matrix()
    scale = 6
    image = QImage(len(matrix) * scale, len(matrix) * scale, QImage.Format.Format_RGB32)
    image.fill(QColor('white'))
    painter = QPainter(image)
    for y, row in enumerate(matrix):
        for x, black in enumerate(row):
            if black:
                painter.fillRect(x * scale, y * scale, scale, scale, QColor('black'))
    painter.end()
    return image


class DesktopWindow(QMainWindow):
    def __init__(self, *, auto_start: bool = True):
        super().__init__()
        self.receiver = ReceiverController()
        self.qr_key = None
        self.last_logs = []
        self.setWindowTitle('GamePadroid · Receptor')
        self.resize(860, 730)
        self.setMinimumSize(720, 660)
        icon = Path(__file__).resolve().parent / 'packaging/gamepadroid.png'
        if icon.exists():
            self.setWindowIcon(QIcon(str(icon)))
        body = QWidget()
        self.setCentralWidget(body)
        layout = QVBoxLayout(body)
        layout.setContentsMargins(24, 20, 24, 20)
        title = QLabel('GAMEPADROID')
        title.setStyleSheet('font-size: 26px; font-weight: bold; color: #b6f46a')
        layout.addWidget(title)
        self.status = QLabel('Detenido')
        layout.addWidget(self.status)
        columns = QHBoxLayout()
        layout.addLayout(columns)
        config = QGroupBox('Receptor')
        form = QFormLayout(config)
        self.port = QSpinBox()
        self.port.setRange(1, 65535)
        self.port.setValue(9876)
        self.backend = QComboBox()
        for label, value in [('Automático', 'auto'), ('Linux (uinput)', 'linux'),
                             ('Windows (ViGEmBus)', 'windows'), ('Solo diagnóstico', 'none')]:
            self.backend.addItem(label, value)
        form.addRow('Puerto UDP', self.port)
        form.addRow('Mando virtual', self.backend)
        self.start_button = QPushButton('Iniciar receptor')
        self.stop_button = QPushButton('Detener')
        self.start_button.clicked.connect(self.start)
        self.stop_button.clicked.connect(self.receiver.stop)
        form.addRow(self.start_button, self.stop_button)
        help_text = QLabel('Hasta 4 teléfonos en la misma red Wi-Fi.\n'
                           'Si Windows muestra un aviso, permite redes privadas.\n\n'
                           'Linux: acceso a /dev/uinput.\nWindows: controlador ViGEmBus instalado.')
        help_text.setWordWrap(True)
        form.addRow(help_text)
        columns.addWidget(config, 1)
        pairing = QGroupBox('Conectar por QR')
        pair_layout = QVBoxLayout(pairing)
        pair_layout.addWidget(QLabel('IP de tu Wi-Fi o Ethernet:'))
        self.address = QComboBox()
        self.address.currentTextChanged.connect(self.refresh_qr)
        pair_layout.addWidget(self.address)
        self.qr_label = QLabel()
        self.qr_label.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.qr_label.setMinimumSize(260, 260)
        pair_layout.addWidget(self.qr_label)
        self.qr_hint = QLabel('Inicia el receptor para mostrar el QR.')
        self.qr_hint.setWordWrap(True)
        pair_layout.addWidget(self.qr_hint)
        columns.addWidget(pairing, 1)
        self.players = QLabel('Ningún mando conectado.')
        self.players.setWordWrap(True)
        layout.addWidget(self.players)
        self.monitor = QLabel('Esperando controles…')
        self.monitor.setWordWrap(True)
        self.monitor.setStyleSheet('font-family: monospace; font-size: 11px; color: #b6f46a')
        layout.addWidget(self.monitor)
        layout.addWidget(QLabel('Actividad'))
        self.logs = QPlainTextEdit()
        self.logs.setReadOnly(True)
        layout.addWidget(self.logs, 1)
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.refresh)
        self.timer.start(300)
        self.refresh()
        if auto_start:
            QTimer.singleShot(0, self.start)

    def start(self):
        self.receiver.start('0.0.0.0', self.port.value(), self.backend.currentData())
        self.refresh()

    def show_linux_setup_notice(self):
        message = QMessageBox(self)
        message.setWindowTitle('Preparar el mando virtual en Linux')
        message.setIcon(QMessageBox.Icon.Information)
        message.setText(
            'Para crear mandos virtuales en Linux, recomendamos ejecutar '
            '<b>prepare-linux.sh</b>, incluido junto al AppImage.'
        )
        message.setInformativeText(
            'Abre una terminal en la carpeta donde descargaste los archivos y '
            'ejecuta <code>bash prepare-linux.sh</code>. El script pide '
            'confirmación antes de cambiar la configuración y agrega tu usuario '
            'al grupo input, que permite acceso a los dispositivos de entrada. '
            'Después, cierra sesión y vuelve a entrar.'
        )
        source_button = message.addButton(
            'Ver código fuente en GitHub', QMessageBox.ButtonRole.ActionRole)
        message.addButton(QMessageBox.StandardButton.Ok)
        message.exec()
        if message.clickedButton() is source_button:
            source_url = QUrl(
                'https://github.com/Dylontech/GamePadroid/blob/main/scripts/prepare-linux.sh')
            if not QDesktopServices.openUrl(source_url):
                QMessageBox.warning(
                    self, 'No se pudo abrir GitHub',
                    f'Abre este enlace para revisar el código:\n{source_url.toString()}')

    def refresh_qr(self, *_):
        data = self.receiver.snapshot()
        host = self.address.currentText()
        key = (host, data['port']) if host and data['status'] in ('listening', 'connected') else None
        if key == self.qr_key:
            return
        self.qr_key = key
        if key:
            payload = f'gamepadroid://connect?version=1&host={host}&port={data["port"]}'
            self.qr_label.setPixmap(QPixmap.fromImage(qr_image(payload)).scaled(
                260, 260, Qt.AspectRatioMode.KeepAspectRatio, Qt.TransformationMode.FastTransformation))
            self.qr_hint.setText(f'{host}:{data["port"]}\nEscanea en cada teléfono: Ajustes → ESCANEAR QR.')
        else:
            self.qr_label.clear()
            self.qr_hint.setText('Inicia el receptor y selecciona una IP de red para mostrar el QR.')

    def refresh(self):
        data = self.receiver.snapshot()
        states = dict(stopped='Detenido', starting='Iniciando…', listening='Esperando teléfonos',
                      connected='Mandos conectados', stopping='Deteniendo…', error='Error: revisa Actividad')
        self.status.setText(states.get(data['status'], data['status']))
        active = data['status'] in ('starting', 'listening', 'connected', 'stopping')
        self.start_button.setEnabled(not active)
        self.stop_button.setEnabled(active and data['status'] != 'stopping')
        self.port.setEnabled(not active)
        self.backend.setEnabled(not active)
        ips = data['ips']
        if [self.address.itemText(i) for i in range(self.address.count())] != ips:
            selected = self.address.currentText()
            self.address.blockSignals(True)
            self.address.clear()
            self.address.addItems(ips)
            if selected in ips:
                self.address.setCurrentText(selected)
            self.address.blockSignals(False)
        self.refresh_qr()
        self.players.setText('\n'.join(
            f'Mando {p["slot"]} · {p["ip"]} · {"Conectado" if p["connected"] else "Sin señal (en neutro)"}'
            for p in data['players']) or 'Ningún mando conectado.')
        self.monitor.setText(data['monitor'] or 'Esperando controles…')
        if data['logs'] != self.last_logs:
            self.logs.setPlainText('\n'.join(data['logs']))
            self.logs.verticalScrollBar().setValue(self.logs.verticalScrollBar().maximum())
            self.last_logs = data['logs']

    def closeEvent(self, event):
        self.timer.stop()
        self.receiver.stop()
        worker = self.receiver._thread
        if worker:
            worker.join(timeout=3)
        event.accept()


def smoke_test(window, app, report):
    """Exercise the actual packaged window and UDP receiver without drivers."""
    started = time.monotonic()
    clients = []
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    window.port.setValue(port)
    window.backend.setCurrentIndex(window.backend.findData('none'))
    window.start_button.click()
    timer = QTimer(window)

    def finish(error=None):
        timer.stop()
        for client in clients:
            client.close()
        window.close()
        Path(report).write_text(json.dumps({'ok': error is None, 'error': error}), encoding='utf-8')
        app.exit(0 if error is None else 1)

    def check():
        try:
            data = window.receiver.snapshot()
            if time.monotonic() - started > 10:
                raise RuntimeError('Timeout esperando al receptor')
            if data['status'] == 'error':
                raise RuntimeError(str(data['logs']))
            if not clients and data['status'] == 'listening':
                for index in range(4):
                    client = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                    client.settimeout(2)
                    clients.append(client)
                    packet = bytes([88, 1, 1, 0, 1 << index, 0]) + bytes(10)
                    client.sendto(packet, ('127.0.0.1', port))
                    assert client.recv(64) == f'GPAD:{index + 1}'.encode()
            if len(data['players']) == 4:
                window.refresh()
                window.address.addItem('192.168.1.50')
                window.address.setCurrentText('192.168.1.50')
                window.refresh_qr()
                assert not window.qr_label.pixmap().isNull()
                assert 'Mando 4' in window.players.text()
                finish()
        except Exception as exc:
            finish(str(exc) or type(exc).__name__)
    timer.timeout.connect(check)
    timer.start(100)


def main():
    parser = argparse.ArgumentParser(description='GamePadroid · Receptor de escritorio')
    parser.add_argument('--smoke-report', help=argparse.SUPPRESS)
    args = parser.parse_args()
    app = QApplication([sys.argv[0]])
    app.setStyle('Fusion')
    app.setStyleSheet('''
        QWidget { background: #101522; color: #e6e9db; font-size: 13px; }
        QGroupBox { border: 1px solid #41516b; border-radius: 8px; margin-top: 14px; padding-top: 18px; }
        QGroupBox::title { subcontrol-origin: margin; left: 12px; }
        QPushButton { background: #b6f46a; color: #101522; padding: 10px; border-radius: 5px; }
        QPushButton:disabled { background: #303c4d; color: #8793a1; }
        QComboBox, QSpinBox, QPlainTextEdit { background: #20293d; padding: 6px; border: 1px solid #41516b; }
    ''')
    window = DesktopWindow(auto_start=not bool(args.smoke_report))
    window.show()
    if args.smoke_report:
        QTimer.singleShot(0, lambda: smoke_test(window, app, args.smoke_report))
    elif sys.platform == 'linux' and os.environ.get('APPIMAGE'):
        QTimer.singleShot(0, window.show_linux_setup_notice)
    return app.exec()


if __name__ == '__main__':
    raise SystemExit(main())
