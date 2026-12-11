{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro taps(n) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 LR10 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% for group in range((n + 31) // 32) %}
{% for tap in range([32, n - 32 * group] | min) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR8 1{% if 32 * group + tap + 1 < n %} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% if in0_d0 > 1 %}
    SET LR11 CR0 ; SET LR12 CR0 ;;
{% endif %}
row:
    SET LR2 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
tile:
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR5 LR9 ; SET LR7 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ;;
{% if s0_k >= 128 %}
chunk:
    {{ taps(128) }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% if s0_k % 128 %}
    {{ taps(s0_k % 128) }}
{% endif %}
    INC LR2 1 ;;
{% if s0_n % 128 %}
    BEQ LR2 {{ cr.tiles }} last_tile ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% if s0_n % 128 %}
    B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
{% endif %}
    INC LR3 1 ; BLT.S LR2 {{ cr.tiles }} tile ;;
{% if in0_d0 > 1 %}
    ADD LR9 LR9 {{ cr.input_stride }} ; INC LR12 1 ;;
    BLT.S LR12 LR14 next_row ;;
    ADD LR11 LR11 {{ cr.chunks }} ; SET LR12 CR0 ;;
    SET LR9 LR11 ;;
next_row:
{% else %}
    ADD LR9 LR9 {{ cr.chunks }} ;;
{% endif %}
    BLT.S LR3 {{ cr.end_row }} row ;;
    HALT ;;
