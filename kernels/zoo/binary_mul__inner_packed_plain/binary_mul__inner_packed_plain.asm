{% macro compute(ds) %}
    BEQ LR14 CR1 identity_{{ ds | replace('.', '_') }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ CR0 CR0 done_{{ ds | replace('.', '_') }} ;;
identity_{{ ds | replace('.', '_') }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
done_{{ ds | replace('.', '_') }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
group:
    SET LR5 CR0 ; INC LR4 1 ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR4 LR15 final_group ;;
    BLT.S LR5 {{ cr.full_complete }} full ;;
    BEQ LR5 {{ cr.full_complete }} full_tail ;;
    BEQ CR0 CR0 zero ;;
final_group:
    BLT.S LR5 {{ cr.final_complete }} full ;;
    BEQ LR5 {{ cr.final_complete }} final_tail ;;
    BEQ CR0 CR0 zero ;;
full:
    {{ compute(cr.ds_pair ~ '.H') }}
    BEQ CR0 CR0 next ;;
full_tail:
    {{ compute(cr.full_ds ~ '.L') }}
    BEQ CR0 CR0 next ;;
final_tail:
    {{ compute(cr.final_ds ~ '.L') }}
    BEQ CR0 CR0 next ;;
zero:
    {{ compute(cr.ds_pair ~ '.L') }}
    BEQ CR0 CR0 next ;;
next:
    INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.group_rows }} row ;;
    INC LR3 1 ; BLT.S LR4 LR15 group ;;
    SET LR4 CR0 ; BLT.S LR3 {{ cr.groups32 }} group ;;
    HALT ;;
