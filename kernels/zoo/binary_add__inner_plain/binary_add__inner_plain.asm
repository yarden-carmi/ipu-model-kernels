{% set chunks = (in0_d3 + 127) // 128 %}
{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
{% macro add_prefetched(mask, next) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 {% if next %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
plane_loop:
    SET LR2 CR0 ;;
{% if chunks <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range(chunks) %}
    {{ add_prefetched(cr.tail ~ '.L' if i == chunks - 1 else 'CR15.L', i != chunks - 1) }}
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
chunk_loop:
    {{ add('CR15.L') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.before_last_chunk }} chunk_loop ;;
    {{ add(cr.tail ~ '.L') }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.last_plane }} plane_loop ;;
    HALT ;;
