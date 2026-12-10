{% macro row(ds) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 last ;;
loop:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunks }} loop ;;
last:
    {{ row(cr.ds_pair ~ '.L') }}
    HALT ;;
