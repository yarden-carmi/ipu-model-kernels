{# The input and output share the channel-lane layout. #}
{% macro finish(ds) %}
    MULT.{% if broadcast == 'none' %}VE{% else %}EE{% endif %} LR2 CR1 0 LR0 {{ cr.ds_pair }}.H {{ (cr.qf_operand if broadcast == 'none' else cr.qf_in0) }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
{% if out0_d1 > 128 and out0_d1 % 128 != 0 %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR4 {{ (out0_d1 + 127) // 128 - 1 }} ;;
{% endif %}
{% if broadcast != 'none' %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1,5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
{% endif %}
    SET LR2 CR0 ;;
    INC LR2 128 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
row:
{% if broadcast == 'none' %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for i in range(2) %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% endif %}
{% if out0_d1 > 128 and out0_d1 % 128 != 0 %}
    BEQ LR3 LR4 tail_row ;;
    {{ finish('H') }}
    INC LR3 1 ; B row_done ;;
tail_row:
    {{ finish('L') }}
    SET LR3 CR0 ;;
row_done:
{% else %}
    {{ finish('L' if out0_d1 <= 128 else 'H') }}
{% endif %}
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR15 row ;;
    HALT ;;
