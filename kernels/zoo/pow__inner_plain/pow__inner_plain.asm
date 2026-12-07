{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    INC LR2 {{ out0_d0 }} ;;
outer:
    SET LR3 CR0 ;;
    INC LR3 {{ chunks - 1 }} ;;
{% if chunks > 1 %}
inner:
    {{ row(cr.mask ~ '.L') }}
    DEC LR3 1 ;;
    BLT.S LR0 LR3 inner ;;
{% endif %}
    {{ row(cr.mask ~ '.H') }}
    DEC LR2 1 ;;
    BLT.S LR0 LR2 outer ;;
    HALT ;;
