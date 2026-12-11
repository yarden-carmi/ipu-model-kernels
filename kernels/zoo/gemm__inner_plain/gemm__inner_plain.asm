{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% if act_out0 | default('identity') == 'generic' %}
    SET LR0 CR0 ; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
{% endif %}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro loadx() %}LD.MULT R1 LR5 {{ cr.in0 }} ; INC LR5 1{% endmacro %}
{% macro chunk(count, next='') %}
    {{ loadx() }} ; SET LR3 LR8 ;;
    {{ loadw() }} ;;
{% for group in range((count + 31) // 32) %}
{% for lane in range([count - group * 32, 32] | min) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR3 1{% if group * 32 + lane + 1 < count %} ; {{ loadw() }}{% else %}{{ next }}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 {{ cr.slot }} ; SET LR1 CR0 ;;
    SET LR2 CR0 ; SET LR9 {{ cr.rows }} ;;
    DEC LR8 1 ; DEC LR1 1 ;;
row:
    SET LR4 CR0 ; SET LR10 {{ cr.stripes }} ;;
    DEC LR4 1 ;;
stripe:
    SET LR5 LR1 ; SET LR7 {{ cr.full_chunks }} ; {{ loadw() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% if s0_k >= 128 %}
k_chunk:
    {{ chunk(128, '; DEC LR7 1 ; BNE LR7 CR1 k_chunk') }}
{% endif %}
{% if s0_k % 128 %}
    {{ chunk(s0_k % 128) }}
{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR10 CR1 tail ;;
{% endif %}
{% if s0_n >= 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% if s0_n % 128 %}
    B advance ;;
{% endif %}
{% endif %}
{% if s0_n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
advance:
{% endif %}
    INC LR2 1 ; DEC LR10 1 ; BNE LR10 CR1 stripe ;;
    ADD LR1 LR1 {{ cr.chunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    HALT ;;
