$clsmr = "<CLASSROOM>"
$org = "<ORG>"
$asmts = gh teacher assignment list $org $clsmr
foreach ($asmt in $asmts) {
    gh teacher assignment lock $org $clsmr $asmt
}
