let
    Origen = GoogleSheets.Contents(#"Indicadors ANR 2026"),
    Hoja = Origen{[name="Detall dades explotació", ItemKind="Table"]}[Data],
    Filas = Table.ToRows(Table.SelectColumns(Hoja,
        List.Transform({1..22}, each "Column" & Text.From(_)))),
    Texto = (v as any) as text => if v = null then "" else Text.Trim(Text.From(v)),
    Fecha = (v as any) as nullable date =>
        try Date.StartOfMonth(Date.From(v, "es-ES")) otherwise null,
    Numero = (v as any) as nullable number =>
        if v = null or Texto(v) = "" then null else Number.From(v, "es-ES"),
    // Locate the two observed header blocks, rather than fixing worksheet row numbers.
    CabRatios = List.PositionOf(List.Transform(Filas, each
        Texto(_{1}) = "BCN Nord" and Texto(_{4}) = "BCN Sud"
        and Texto(_{19}) = "Distribució"), true),
    CandidatasVolumen = List.Select(List.Positions(Filas), (i) =>
        i < CabRatios and Texto(Filas{i}{9}) = "Mes"
        and Texto(Filas{i}{10}) = "BCN Nord"),
    CabVolumen = if List.IsEmpty(CandidatasVolumen) then -1
        else List.Last(CandidatasVolumen),
    Validar = if CabRatios < 0 or CabVolumen < 0 then
        error "No se encuentran las cabeceras ANR de Detall dades explotació."
        else true,
    Ratios = if Validar then List.FirstN(List.Skip(Filas, CabRatios + 2),
        each Fecha(_{0}) <> null) else {},
    Volumenes = List.FirstN(List.Skip(Filas, CabVolumen + 1),
        each Fecha(_{9}) <> null),
    Gerencias = {"Barcelona Nord", "Barcelona Sud", "La Mina + Sant Roc",
        "Besòs", "Llobregat Nord", "Llobregat Sud", "Distribució"},
    Registros = List.Combine(List.Transform(Ratios, (fila) =>
        let
            Mes = Fecha(fila{0}),
            VolMes = List.Select(Volumenes, each Fecha(_{9}) = Mes),
            Vol = if List.Count(VolMes) <> 1 then
                error "El mes del ratio no tiene un único volumen ANR de 12 meses."
                else VolMes{0}
        in List.Transform({0..6}, (i) => [
            fecha = Mes,
            gerencia = Gerencias{i},
            anr_12m_hm3 = Numero(Vol{10 + i}),
            anr_m3_km_dia = Numero(fila{1 + 3*i}),
            anr_l_esc_dia = Numero(fila{2 + 3*i}),
            anr_l_subm_dia = Numero(fila{3 + 3*i})
        ]))),
    Tabla = Table.FromRecords(Registros, type table [fecha=date, gerencia=text,
        anr_12m_hm3=nullable number, anr_m3_km_dia=nullable number,
        anr_l_esc_dia=nullable number, anr_l_subm_dia=nullable number]),
    Resultado = if Table.IsEmpty(Tabla) then
        error "El bloque ANR de 12 meses no contiene fechas válidas." else Tabla
in
    Resultado
