let
    // Convertir los textos dentro del try; declarar type number no convierte el valor.
    Numero = (valor as any, columna as text, vacio as nullable number) as nullable number =>
        if valor = null then vacio
        else if Value.Is(valor, type number) then valor
        else
            let
                texto = Text.Trim(Text.Replace(Text.From(valor, "es-ES"), Character.FromNumber(160), " ")),
                resultado = try Number.FromText(texto, "es-ES")
            in
                if Text.Upper(texto) = "PENDENT" then null
                else if texto = "" or texto = "-" then vacio
                else if resultado[HasError] then
                    error Error.Record("DataFormat.Error", "Valor no numérico en " & columna, [Columna = columna, Valor = valor])
                else resultado[Value],
    Origen = GoogleSheets.Contents(#"consumos limitadores"),
    TablaOrigen = Origen{[name="resumen limitaciones",ItemKind="Table"]}[Data],
    ErroresComoNull = Table.ReplaceErrorValues(TablaOrigen, List.Transform(Table.ColumnNames(TablaOrigen), each {_, null})),
    TipoInicial = Table.TransformColumns(ErroresComoNull, {{"Column21", each Numero(_, "Column21 / coeficiente_euro", null), type nullable number}}),
    Rellenado = Table.FillDown(TipoInicial, {"Column21"}),
    Encabezados = Table.PromoteHeaders(Rellenado, [PromoteAllScalars = true, Culture = "es-ES"]),
    SinFilasVacias = Table.SelectRows(Encabezados, each not List.IsEmpty(List.RemoveMatchingItems(Record.FieldValues(_), {"", null}))),
    FiltrarDOP = Table.SelectRows(SinFilasVacias, each ([DOP] <> "")),
    LimitarFilas = Table.Range(FiltrarDOP, 0, 156),
        QuitarColumnas = Table.RemoveColumns(
        LimitarFilas,
        {
            "COMENTARIS",
            "Observacions",
            "Nº puntas Despues limitacion",
            "Nº puntas Antes",
            "Dif (m3/d)",
            "Dif (m3/2anys)",
            "Dif (€/2anys)",
            "Dif (%/2anys)",
            "Dif (m3/any)",
            "Dif (€/any)",
            "Dif (%/any)",
            "Cabal limitació",
            "Resultat canvi de contracte (€/any)"
        },
        MissingField.Ignore
    ),
    RenombrarColumnas = Table.RenameColumns(QuitarColumnas, {{"1,8", "coeficiente_euro"}, {"DOP", "gerencia"}, {"Data instal·lació", "data_instal"}, {"Pol.subm", "polissa_subm"}, {"Pol. ramal", "polissa_ramal"}, {"Cabal contractat (m3/h)", "cabal_contract_m3/h"}, {"Mitjana cabal màxim pre (m³/h)", "mitjana_cabal_maxi_pre_(m³/h)"}, {"Mitjana cabal màxim post (m³/h)", "mitjana_cabal_maxi_post_(m³/h)"}, {"Consum mig diari(m3/d) ", "consum_mig_diari(m3/d)"}, {"Mitja consum diari post (m3/d) ", "mitja_consum_diari_post_(m3/d)"}, {"Titular subministrament", "titular_subministro"}}),
    ReemplazarGerencia = Table.ReplaceValue(RenombrarColumnas, each [gerencia], each if [gerencia] = "BCN N" then "Barcelona Nord" else if [gerencia] = "BCN S" or [gerencia] = "BCNS" then "Barcelona Sud" else if [gerencia] = "LLOB N" then "Llobregat Nord" else if [gerencia] = "LLOB S" then "Llobregat Sud" else if [gerencia] = "BES" then "Besòs" else [gerencia], Replacer.ReplaceValue, {"gerencia"}),
    CorregirFechas = Table.ReplaceValue(ReemplazarGerencia, "????", #date(2100, 1, 1), Replacer.ReplaceValue, {"data_instal"}),
    LimpiarPre = Table.TransformColumns(CorregirFechas, {{"mitjana_cabal_maxi_pre_(m³/h)", each if Value.Is(_, type text) and Text.Upper(Text.Trim(_)) = "LIMITADOR DN80" then null else Numero(_, "mitjana_cabal_maxi_pre_(m³/h)", 0), type nullable number}}),
    LimpiarPost = Table.TransformColumns(LimpiarPre, {{"mitjana_cabal_maxi_post_(m³/h)", each Numero(_, "mitjana_cabal_maxi_post_(m³/h)", 0), type nullable number}}),
    LimpiarConsumPost = Table.TransformColumns(LimpiarPost, {{"mitja_consum_diari_post_(m3/d)", each Numero(_, "mitja_consum_diari_post_(m3/d)", 0), type nullable number}}),
    LimpiarConsumMig = Table.TransformColumns(LimpiarConsumPost, {{"consum_mig_diari(m3/d)", each Numero(_, "consum_mig_diari(m3/d)", 0), type nullable number}}),
    FilasFiltradas = Table.SelectRows(LimpiarConsumMig, each ([#"cabal_contract_m3/h"] <> "10 (16 LIMITADOR)" and [#"cabal_contract_m3/h"] <> "10/16" and [#"cabal_contract_m3/h"] <> "16/25" and [#"cabal_contract_m3/h"] <> "6,3/10")),
    NumerosRestantes = Table.TransformColumns(FilasFiltradas, {{"cabal_contract_m3/h", each Numero(_, "cabal_contract_m3/h", 0), type nullable number}, {"coeficiente_euro", each Numero(_, "coeficiente_euro", null), type nullable number}}),
    TiposFinales = Table.TransformColumnTypes(NumerosRestantes, {{"polissa_subm", type text}, {"polissa_ramal", type text}, {"data_instal", type date}, {"mitjana_cabal_maxi_pre_(m³/h)", type number}, {"mitjana_cabal_maxi_post_(m³/h)", type number}, {"consum_mig_diari(m3/d)", type number}, {"mitja_consum_diari_post_(m3/d)", type number}, {"titular_subministro", type text}, {"gerencia", type text}, {"cabal_contract_m3/h", type number}}, "es-ES"),
    ValorReemplazado = Table.ReplaceValue(TiposFinales, "-", "No Disponible", Replacer.ReplaceText, {"polissa_ramal"}),
    ValorReemplazado2 = ValorReemplazado,
    ValorReemplazado1 = Table.ReplaceValue(ValorReemplazado2, "", "No Disponible", Replacer.ReplaceValue, {"polissa_ramal"}),
    // Conservar null para las mediciones PENDENT; no representan un caudal cero.
    ValorReemplazado3 = ValorReemplazado1,
    TipoCambiado = Table.TransformColumnTypes(ValorReemplazado3, {{"mitja_consum_diari_post_(m3/d)", type number}}),
    #"Poner En Mayúsculas Cada Palabra" = Table.TransformColumns(TipoCambiado,{{"titular_subministro", Text.Proper, type text}}),
    #"Consultas combinadas" = Table.NestedJoin(#"Poner En Mayúsculas Cada Palabra", {"gerencia"}, dim_gerencia, {"gerencia"}, "dim_gerencia", JoinKind.LeftOuter),
    #"Se expandió dim_gerencia" = Table.ExpandTableColumn(#"Consultas combinadas", "dim_gerencia", {"gerencia_id"}, {"gerencia_id"}),
    #"Columnas quitadas" = Table.RemoveColumns(#"Se expandió dim_gerencia",{"gerencia"}),
    #"Columnas reordenadas" = Table.ReorderColumns(#"Columnas quitadas",{"gerencia_id", "titular_subministro", "data_instal", "polissa_subm", "polissa_ramal", "cabal_contract_m3/h", "mitjana_cabal_maxi_pre_(m³/h)", "mitjana_cabal_maxi_post_(m³/h)", "consum_mig_diari(m3/d)", "mitja_consum_diari_post_(m3/d)", "coeficiente_euro"}),
    #"Personalizada agregada" = Table.AddColumn(#"Columnas reordenadas", "Dif (m3/d)", each [#"mitja_consum_diari_post_(m3/d)"]-[#"consum_mig_diari(m3/d)"]),

    //utiliza 360 por necesidad del negocio, aunque sea bisiesto o 365 Uriol o Albert 
    #"Personalizada agregada1" = Table.AddColumn(#"Personalizada agregada", "Dif (m3/any)", each [#"Dif (m3/d)"] * 360),
    #"Personalizada agregada2" = Table.AddColumn(#"Personalizada agregada1", "Dif (€/any)", each [#"Dif (m3/any)"]*[coeficiente_euro]),
    #"Personalizada agregada3" = Table.AddColumn(#"Personalizada agregada2", "Dif (%/any)", each try 
        ([#"mitja_consum_diari_post_(m3/d)"] - [#"consum_mig_diari(m3/d)"]) / [#"consum_mig_diari(m3/d)"] 
        otherwise 
        null)
in
    #"Personalizada agregada3"
