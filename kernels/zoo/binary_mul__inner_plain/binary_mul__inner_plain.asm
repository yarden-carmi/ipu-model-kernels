{# Rows of 128 lanes, two per input row (chunk 0 full, chunk 1 holds the last lanes): one word a row.
   The constant row (0.125) sits in R0; each word multiplies the row loaded one word earlier and loads the next. #}
{% macro row(ds, next_load, branch) %}
    MULT.RC.VV LR0 R0 0 LR5 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; {% if next_load %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR1 ; {% endif %}INC.MODP2 LR0 LR3 9 ; {% if next_load %}INC.MODP2 LR1 LR3 9 ; {% endif %}INC LR2 1 {% if branch %}; BLT.S LR2 LR4 loopA {% endif %};;
{% endmacro %}
    SET LR5 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR3 128 ; INC LR0 128 ; SET LR4 {{ cr.rows_m3 }} ;;
    LD.MULT R0 LR5 {{ cr.c0 }} ; INC LR0 128 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR1 ; INC LR0 128 ; BEQ {{ cr.rows_m2 }} CR0 finalA ;;
loopA:
{{ row(cr.ds128, true, false) }}
loopB:
{{ row(cr.dlast, true, true) }}
finalA:
{{ row(cr.ds128, true, false) }}
    {{ row(cr.dlast, false, false) }}
    HALT ;;
