    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 127) // 128) <= 32 %}
{% for g in range(in0_d0 * in0_d1) %}
{% for c in range((in0_d2 + 127) // 128) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ 'L' if c == (in0_d2 + 127) // 128 - 1 else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
{% endfor %}
{% else %}
group:
    SET LR3 CR0 ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B row ;;
last:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
{% endif %}
    HALT ;;
