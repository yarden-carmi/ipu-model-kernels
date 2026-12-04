{#- Pass A: every row, full lanes. Pass B: the last row of each group of g rows, with its partial lanes (ds_last), so the padding lanes are written 0. -#}
{% macro pass(tag, ds, stride, limit_entry, looplimit) %}
    BGE.S LR0 {{ limit_entry }} {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ stride }} ; ADD LR3 LR3 {{ stride }} ; BLT.S LR3 {{ looplimit }} {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR1 LR1 {{ stride }} ;;
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
{{ pass("a", cr.ds_full, "CR1", cr.limit0, cr.looplimit0) }}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 {{ cr.gm1 }} ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{{ pass("b", cr.ds_last, cr.g, cr.limitg, cr.looplimitg) }}
    HALT ;;
