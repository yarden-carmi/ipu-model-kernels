{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR1 1 ; INC LR4 1 ;;
{% endmacro %}
{% macro fast(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
batch:
    SET LR7 CR0 ; SET LR4 LR6 ;;
{% if (out0_d2 + 127) // 128 <= 32 %}
    DEC LR4 1 ;;
{% endif %}
row:
{% if (out0_d2 + 127) // 128 <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range((out0_d2 + 127) // 128) %}
    {{ fast(cr.tail ~ '.L' if i == (out0_d2 + 127) // 128 - 1 else cr.full ~ '.L', i != (out0_d2 + 127) // 128 - 1) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
{% if out0_d2 > 128 %}
chunk:
    {{ add(cr.full ~ '.L') }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.before_tail }} chunk ;;
{% endif %}
    {{ add(cr.tail ~ '.L') }}
{% endif %}
    ADD LR4 LR4 {{ cr.jump }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.height }} row ;;
    ADD LR6 LR6 {{ cr.blocks }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.batches }} batch ;;
    HALT ;;
