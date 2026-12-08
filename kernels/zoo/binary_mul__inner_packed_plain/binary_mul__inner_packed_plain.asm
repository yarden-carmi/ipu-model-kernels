{% macro group(partial) %}
 {% set valid = (((in0_d2 - 1) % 4 + 1) if partial else 4) * in0_d3 %}
 {% if (in0_d3 * 4 + 127) // 128 > 32 %}
 SET LR5 CR0 ;;
wide_{{ 'partial' if partial else 'full' }}:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
 {% if partial %}BLT.S {{ cr.partial_end }} LR5 zero_partial ;;
 {% endif %}BEQ LR5 {{ cr.partial_end if partial else cr.full_end }} tail_{{ 'partial' if partial else 'full' }} ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
 BEQ CR0 CR0 next_{{ 'partial' if partial else 'full' }} ;;
tail_{{ 'partial' if partial else 'full' }}:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.partial_ds if partial else cr.row_tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
 {% if partial %}BEQ CR0 CR0 next_partial ;;
zero_partial:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
 {% endif %}next_{{ 'partial' if partial else 'full' }}:
 INC LR5 1 ; BLT.S LR5 {{ cr.full_end }} wide_{{ 'partial' if partial else 'full' }} ;;
 {% else %}
 {% for i in range((in0_d3 * 4 + 127) // 128) %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 {{ 'CR1' if in0_d3 == 32 else 'LR0' }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if i * 128 >= valid %}{{ cr.zero_ds }}.L{% elif (i + 1) * 128 >= valid %}{{ cr.partial_ds if partial else cr.row_tail_ds }}.L{% else %}{{ cr.ds_pair }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
 {% endfor %}
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR4 CR0 ;;
 DEC LR4 1 ;;
 {% if in0_d3 != 32 %}
 MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
 INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
 ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {% if in0_d3 != 1500 %}
 MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 {% for i in range(3) %}
 MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
 {% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {% endif %}
 {% endif %}
plane:
 SET LR3 CR0 ;;
 {% if in0_d2 > 4 %}
group_loop:
 {{ group(false) }}
 INC LR3 1 ; BLT.S LR3 {{ cr.groups_per_plane }} group_loop ;;
 {% endif %}
 {{ group(true) }}
 INC LR2 1 ; BLT.S LR2 {{ cr.plane_count }} plane ;;
 HALT ;;
