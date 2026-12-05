{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro tap(x,y) %}
    SET LR6 LR0 ;;
    {% if x < padding %}DEC LR6 {{ padding-x }} ;;{% elif x > padding %}INC LR6 {{ x-padding }} ;;{% endif %}
    BLT.S LR6 CR0 skip_{{x}}_{{y}} ;;
    BGE.S LR6 {{ cr.width }} skip_{{x}}_{{y}} ;;
    {# rows are ordered by x then channel #}
    SET LR6 LR3 ;;
    {% if x < padding %}SUB LR6 LR6 {{ cr.channels }} ;;{% elif x > padding %}ADD LR6 LR6 {{ cr.channels }} ;;{% endif %}
    {% if in0_d2 < 128 %}
    SET LR7 CR0 ;;
    vector_channel_{{x}}_{{y}}:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR11 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR15 ;;
    MULT.RC.VV LR{{ 12 + y }} R0 0 LR9 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; INC LR6 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.bound }} vector_channel_{{x}}_{{y}} ;;
    {% else %}
    {% for panel in range((in0_d1 + 127)//128) %}
    SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ;;
    INC LR5 1 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ;;
    INC LR5 1 ;;
    channel_{{x}}_{{y}}_{{panel}}:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR11 ;;
    MULT.RC.VE LR{{ 12 + y }} LR8 0 {{ 'LR4' if y == 0 else ('LR10' if y == 2 else 'LR9') }} {{ ds }} {{ qi }} ; ACC.ADD ; INC LR8 1 ;;
    INC LR8 128 ;;
    MULT.RC.VE LR{{ 12 + y }} LR8 0 {{ 'LR4' if y == 0 else ('LR10' if y == 2 else 'LR9') }} {{ ds }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; INC LR7 1 ;;
    DEC LR8 128 ; BLT.S LR7 {{ cr.bound if panel == (in0_d1 - 1)//128 else cr.full_count }} channel_{{x}}_{{y}}_{{panel}} ;;
    {% endfor %}
    {% endif %}
    B end_{{x}}_{{y}} ;;
    skip_{{x}}_{{y}}:
    ADD LR5 LR5 {{ cr.skip }} ;;
    end_{{x}}_{{y}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; INC LR4 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR11 128 ; INC LR15 128 ;;
    INC LR15 128 ;;
    INC LR12 127 ; INC LR13 128 ; INC LR14 129 ;;
column:
    SET LR1 CR0 ; SET LR5 CR0 ;;
output:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR9 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
{% for x in range(kw) %}{% for y in range(kh) %}{{ tap(x,y) }}{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.output_last }} output ;;
    INC LR0 1 ; ADD LR3 LR3 {{ cr.channels }} ; BLT.S LR0 {{ cr.width_last }} column ;;
    HALT ;;
