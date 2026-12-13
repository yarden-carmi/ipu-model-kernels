{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR1 CR0 ;;
batch:
    SET LR5 CR0 ;;
{% if out0_d1 >= 256 %}
full_group:
    SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
full_row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; INC LR6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR6 {{ cr.group_rows }} full_row ;;
    INC LR5 1 ; BLT.S LR5 {{ cr.full_groups }} full_group ;;
{% endif %}
{% if out0_d1 % 256 %}
    SET LR6 CR0 ;;
valid:
    INC LR6 1 ; BEQ LR6 {{ cr.valid_rows }} last_valid ;;
    {{ add('CR15.L') }}
    B valid ;;
last_valid:
    {{ add(cr.tail ~ '.L') }}
{% if ((out0_d1 % 256) * out0_d2 + 127) // 128 < out0_d2 * 2 %}
padding:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR1 ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.group_rows }} padding ;;
{% endif %}
{% endif %}
    DEC LR12 1 ; BGT.S LR12 CR1 batch ;;
    HALT ;;
