{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR2 CR0 ; DEC LR5 1 ;;
outer:
    SET LR3 CR0 ;;
group:
    SET LR4 CR0 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.group_count }} partial ;;
full:
    INC LR4 1 ;;
    BEQ LR4 {{ cr.chunks }} full_last ;;
    {{ row(cr.full_ds ~ '.H') }}
    B full ;;
full_last:
    {{ row(cr.full_ds ~ '.L') }}
    B group ;;
partial:
    INC LR4 1 ;;
    BLT.S {{ cr.partial_chunks }} LR4 zero ;;
    BEQ LR4 {{ cr.partial_chunks }} partial_last ;;
    {{ row(cr.full_ds ~ '.H') }}
    B partial_next ;;
partial_last:
    {{ row(cr.partial_ds ~ '.L') }}
    B partial_next ;;
zero:
    {{ row(cr.zero_ds ~ '.L') }}
partial_next:
    BLT.S LR4 {{ cr.chunks }} partial ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.outer_count }} outer ;;
    HALT ;;
