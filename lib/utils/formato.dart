/// Pesos mexicanos: $4,860 (sin decimales si es entero) o $92.50.
String pesos(num valor) {
  final negativo = valor < 0;
  final abs = valor.abs();
  final entero = abs.truncate();
  final centavos = ((abs - entero) * 100).round();
  final digitos = entero.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digitos.length; i++) {
    if (i > 0 && (digitos.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digitos[i]);
  }
  final decimales = centavos == 0 ? '' : '.${centavos.toString().padLeft(2, '0')}';
  return '${negativo ? '-' : ''}\$$buffer$decimales';
}

String hora(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String haceCuanto(DateTime t, [DateTime? ahora]) {
  final min = (ahora ?? DateTime.now()).difference(t).inMinutes;
  if (min < 1) return 'Hace un momento';
  if (min < 60) return 'Hace $min min';
  return 'Hace ${min ~/ 60} h';
}

String dosDigitos(int n) => n.toString().padLeft(2, '0');

String numeroComanda(int n) => '#${n.toString().padLeft(3, '0')}';

const _dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String fechaCorta(DateTime t) => '${_dias[t.weekday - 1]} ${t.day} ${_meses[t.month - 1]}';

/// "Taco de pastor" se muestra como "Pastor" en listas compactas.
String nombreCorto(String nombre) {
  const prefijo = 'Taco de ';
  if (!nombre.startsWith(prefijo)) return nombre;
  final resto = nombre.substring(prefijo.length);
  return resto[0].toUpperCase() + resto.substring(1);
}
