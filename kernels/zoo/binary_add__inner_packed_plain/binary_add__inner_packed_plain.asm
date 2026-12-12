{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
batch:
{% if out0_d1 // 256 %}
    SET LR2 CR0 ;;
full_group:
    SET LR3 CR0 ;;
full_row:
    {{ row(cr.tail ~ '.L') }}
    INC LR3 1 ;; BLT.S LR3 {{ cr.group_size }} full_row ;;
    INC LR2 1 ;; BLT.S LR2 {{ cr.full_groups }} full_group ;;
{% endif %}
{% if out0_d1 % 256 %}
    SET LR3 CR0 ;;
{% if ((out0_d1 % 256) * out0_d2 + 127) // 128 > 1 %}
    SET LR4 {{ cr.valid_rows }} ;; DEC LR4 2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
partial_rows:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR6 LR1 ; INC LR1 1 ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR4 partial_rows ;;
{% endif %}
    {{ row(cr.partial ~ '.L') }}
    INC LR3 1 ;;
{% if ((out0_d1 % 256) * out0_d2 + 127) // 128 < out0_d2 * 2 %}
zero_rows:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;; BLT.S LR3 {{ cr.group_size }} zero_rows ;;
{% endif %}
{% endif %}
    INC LR5 1 ;; BLT.S LR5 {{ cr.batches }} batch ;;
    HALT ;;
