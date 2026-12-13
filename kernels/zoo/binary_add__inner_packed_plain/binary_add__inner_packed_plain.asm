{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
batch:
{% if out0_d1 // 256 %}
    SET LR2 {{ cr.full_rows }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (out0_d1 // 256) * out0_d2 * 2 > 1 %}
    DEC LR2 1 ;;
full:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; DEC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BGT.S LR2 CR1 full ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endif %}
{% if out0_d1 % 256 %}
{% if ((out0_d1 % 256) * out0_d2 + 127) // 128 > 1 %}
    SET LR2 {{ cr.valid_rows }} ;;
    DEC LR2 1 ;;
partial:
    {{ add(cr.tail ~ '.L') }}
    DEC LR2 1 ; BGT.S LR2 CR1 partial ;;
{% endif %}
    {{ add(cr.partial_tail ~ '.L') }}
{% if out0_d2 * 2 > ((out0_d1 % 256) * out0_d2 + 127) // 128 %}
    SET LR2 {{ cr.zero_rows }} ;;
zeros:
    SET LR4 LR1 ; INC LR1 1 ; DEC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BGT.S LR2 CR1 zeros ;;
{% endif %}
{% endif %}
    DEC LR3 1 ; BGT.S LR3 CR1 batch ;;
    HALT ;;
