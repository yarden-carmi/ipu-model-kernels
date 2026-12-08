{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR2 CR0 ; DEC LR5 1 ;;
    BEQ {{ cr.partial_ds }}.L {{ cr.full_ds }}.L full_init ;;
    BEQ {{ cr.partial_chunks }} CR1 single_init ;;
outer:
    SET LR4 CR0 ;;
inner:
    INC LR4 1 ;;
    BEQ LR4 {{ cr.partial_chunks }} last ;;
    {{ row(cr.full_ds ~ '.L') }}
    B inner ;;
last:
    {{ row(cr.partial_ds ~ '.L') }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.group_count }} outer ;;
    HALT ;;
single_init:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
single:
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ;;
    BEQ LR2 {{ cr.group_count }} single_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.partial_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ; B single ;;
single_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.partial_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    HALT ;;
full_init:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
full_loop:
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ;;
    BEQ LR2 {{ cr.total_rows }} full_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ; B full_loop ;;
full_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    HALT ;;
