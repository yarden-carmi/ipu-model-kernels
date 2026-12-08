{% macro product(ds, branch) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 {% if branch %}; B next{% endif %} ;;
{% endmacro %}
    BEQ LR6 CR0 general ; SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; SET LR2 {{ cr.packed_groups }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
    BEQ LR2 CR0 fast_last ; DEC LR2 1 ;;
fast_loop:
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR2 fast_loop ;;
fast_last:
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
general:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR5 1 ;;
group:
    SET LR4 CR0 ; INC LR3 1 ;;
row:
    INC LR4 1 ;;
    BEQ LR3 {{ cr.groups_per_outer }} tail_group ;;
    BEQ LR4 {{ cr.packed_chunks }} normal_last ;;
    {{ product(cr.full_ds ~ '.L', true) }}
normal_last:
    {{ product(cr.packed_ds ~ '.L', true) }}
tail_group:
    BLT.S {{ cr.tail_chunks }} LR4 zero ;;
    BEQ LR4 {{ cr.tail_chunks }} tail_last ;;
    {{ product(cr.full_ds ~ '.L', true) }}
tail_last:
    {{ product(cr.zero_ds ~ '.H', true) }}
zero:
    {{ product(cr.zero_ds ~ '.L', false) }}
next:
    BLT.S LR4 {{ cr.packed_chunks }} row ;;
    BNE LR3 {{ cr.groups_per_outer }} not_reset ;;
    SET LR3 CR0 ;;
not_reset:
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.packed_groups }} group ;;
    HALT ;;
