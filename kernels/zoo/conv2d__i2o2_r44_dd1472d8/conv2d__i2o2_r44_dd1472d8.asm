{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set clean = kh - 1 > padding or (out0_d2 - 1) * stride >= in0_d2 %}
{% set input_base = cr.clean_input if clean else cr.in0 %}

{# LR7 points to the resident channel; LR15 selects its residual weight. #}
{% macro mac(last) %}
    MULT.RC.VE LR12 LR8 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; ADD LR15 LR8 LR11 ;;
    MULT.RC.VE LR12 LR15 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD {% if not last %}; LD.MULT.CYCLIC LR7 {{ input_base }} LR11 ; ADD LR7 LR7 {{ cr.in0_d3 }} ; INC LR8 1 {% endif %}
{% endmacro %}

{% macro tap(y,x) %}
{% set tag = y ~ '_' ~ x %}
    SET LR6 LR2 ; SET LR10 CR0 ; SET LR12 LR11 ;;
{% if x < padding %}    DEC LR6 {{ padding-x }} ;;{% elif x > padding %}    INC LR6 {{ x-padding }} ;;{% endif %}
{% if y < padding %}    DEC LR12 {{ padding-y }} ;;{% elif y > padding %}    INC LR12 {{ y-padding }} ;;{% endif %}
    BLT.S LR6 CR0 skip_{{ tag }} ;;
    BGE.S LR6 {{ cr.in0_d3 }} skip_{{ tag }} ;;
    SET LR7 LR6 ;;
block_{{ tag }}:
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR10 1 ; SET LR8 CR0 ;;
    INC LR5 1 ; LD.MULT R1 LR5 {{ cr.weights }} ;;
    SET LR9 LR14 ; LD.MULT.CYCLIC LR7 {{ input_base }} LR11 ; INC LR5 1 ;;
{% if in0_d1 > 128 %}
    BGE.S LR10 {{ cr.blocks }} ready_{{ tag }} ;;
    SET LR9 LR13 ;;
ready_{{ tag }}:
{% endif %}
    BEQ LR8 LR9 last_{{ tag }} ; DEC LR9 1 ;;
channel_{{ tag }}:
    {{ mac(false) }} ; BLT.S LR8 LR9 channel_{{ tag }} ;;
last_{{ tag }}:
    {{ mac(true) }} ; ADD LR7 LR7 {{ cr.in0_d3 }} ; BLT.S LR10 {{ cr.blocks }} block_{{ tag }} ;;
    B end_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR5 LR5 {{ cr.blocks }} ;;
    ADD LR5 LR5 {{ cr.blocks }} ;;
end_{{ tag }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR11 CR0 ; SET LR4 CR0 ;;
{% if clean %}
    SET LR7 CR0 ;;
sanitize:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.clean_input }} LR7 ;;
    INC LR7 1 ;;
    BLT.S LR7 LR6 sanitize ;;
{% endif %}
    INC LR11 128 ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; SET LR15 LR11 ;;
    INC LR15 128 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR15 ;;
oc:
    SET LR2 CR0 ; SET LR3 LR1 ;;
ox:
    LD.MULT R0 LR4 {{ cr.weights }} ; SET LR5 LR4 ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y,x) }}{% endfor %}{% endfor %}
{% if stride == 2 %}
    ACTIVATE.QUANTIZE identity {{ cr.span }}.L {{ qo }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.STRIDE 64 on off LR0 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR2 {{ stride }} ; ADD LR3 LR3 {{ cr.out0_d1 }} ;;
    BLT.S LR2 {{ cr.xend }} ox ;;
    INC LR1 1 ; SET LR4 LR5 ;;
    BLT.S LR1 {{ cr.out0_d1 }} oc ;;
    HALT ;;
