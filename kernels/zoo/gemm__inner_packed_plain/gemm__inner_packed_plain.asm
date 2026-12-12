{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro mac(prefetch, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.planes }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro chunk(width, tag, more) %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR3 LR15 ;;
{% for group in range((width + 31) // 32) %}
{% for i in range([32, width - 1 - group * 32] | min) %}
    {{ mac(true) }}
{% endfor %}
{% endfor %}
    {{ mac(more) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR14 {{ cr.in0_d0 }} ; SET LR15 CR0 ;;
    DEC LR15 1 ; DEC LR7 1 ;;
batch:
    SET LR6 CR0 ; SET LR11 {{ cr.s0_n }} ;;
channel:
    SET LR9 LR10 ; SET LR12 CR0 ;;
plane:
    SUB LR2 LR9 {{ cr.planes }} ; SET LR4 LR6 ; LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.planes }} ;;
{% set whole = (s0_k - 1) // 128 %}
{% if whole %}
    SET LR13 {{ cr.whole }} ;;
full_chunk:
    {{ chunk(128, 'full', true) }}
    DEC LR13 1 ; BNE LR13 CR1 full_chunk ;;
{% endif %}
    {{ chunk((s0_k - 1) % 128 + 1, 'last', false) }}
    LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ; INC LR12 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if out0_d2 % (128 // out0_d3) %}
    BEQ LR12 {{ cr.planes }} tail_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR9 1 ; BLT.S LR12 {{ cr.planes }} plane ;;
{% if out0_d2 % (128 // out0_d3) %}
    B next_channel ;;
tail_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR7 ;;
next_channel:
{% endif %}
    INC LR4 1 ;;
    SET LR6 LR4 ; DEC LR11 1 ; BNE LR11 CR1 channel ;;
    ADD LR10 LR10 {{ cr.image_stride }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
