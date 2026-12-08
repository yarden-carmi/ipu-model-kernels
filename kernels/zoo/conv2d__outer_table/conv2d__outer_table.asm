{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set ds = cr.ds_full ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set reuse_edge = stride == 2 and kw == 3 and padding >= 1 %}
{% macro bias_part(acc) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; {{ acc }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
{% endmacro %}
{% macro mac(k, b) %}
    {# Each loaded input channel block is reused for all its channels. #}
    {# Stride two shares tap 2 of the previous pixel with tap 0.
       Tap 2 ends at channel block zero, leaving it in R0. The first
       pixel's tap 0 is always padding, so it cannot read stale R0. #}
    {% if not (reuse_edge and k == 0 and b == 0) %}LD.MULT R0 LR9 {{ cr.in0 }} ;{% endif %} SET LR8 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ [128, cin - 128 * b]|min - 1 }} ;;
channel_{{k}}_{{b}}:
    SET LR7 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR0 LR7 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; BLT.S LR8 LR10 channel_{{k}}_{{b}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR15 ; INC LR15 1 ;;
{% endfor %}
    SET LR15 {{ cr.weights_end }} ;;
    LD.MULT R1 LR15 {{ cr.weights }} ; SET LR14 CR0 ;;
    SET LR15 CR0 ; INC LR14 {{ ob - 1 }} ;;
    INC LR15 128 ;;
block:
    SET LR1 LR11 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR12 CR0 ;;
    DEC LR3 {{ padding }} ; DEC LR12 {{ padding * ib }} ;;
pixel:
    SET LR5 LR4 ; SET LR6 LR3 ; SET LR9 LR12 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ bias_part('ACC.ADD.FIRST') }}
    {{ bias_part('ACC.ADD') }}
{% for k in range(kw) %}
    {% set check_left = k < padding %}
    {% set check_right = (out0_d2 - 1) * stride + k - padding >= in0_d2 %}
    {% if check_left %}
    BLT.S LR6 CR0 skip_{{k}} ;;
    {% endif %}
    {% if check_right %}
    BGE.S LR6 {{ cr.in0_d2 }} skip_{{k}} ;;
    {% endif %}
    {% if reuse_edge and k == kw - 1 %}
        {% if ib > 1 %}INC LR9 {{ ib - 1 }} ;;{% endif %}
        {% for b in range(ib - 1, -1, -1) %}
            {{ mac(k,b) }}
            {% if not loop.last %}DEC LR9 1 ;;{% endif %}
        {% endfor %}
        {% if check_left or check_right %}B next_{{k}} ;;{% endif %}
    {% else %}
        {% for b in range(ib) %}
            {{ mac(k,b) }}
            {% if not loop.last %}INC LR9 1 ;;{% endif %}
        {% endfor %}
        INC LR9 1 {% if check_left or check_right %}; B next_{{k}}{% endif %} ;;
    {% endif %}
{% if check_left or check_right %}
skip_{{k}}:
    ADD LR5 LR5 {{ cr.tap_rows }} ; INC LR9 {{ ib }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
next_{{k}}:
{% endif %}
    INC LR6 1 ;;
{% endfor %}
    MULT.VE LR15 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.MAX ;;
{% if cout % 128 and ob > 1 %}
    BGE.S LR11 LR14 tail ;;
    ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B advance ;;
tail:
{% endif %}
    ACTIVATE.QUANTIZE generic {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
advance:
    INC LR1 {{ ob }} ; INC LR3 {{ stride }} ; INC LR12 {{ stride * ib }} ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d2 }} pixel ;;
    ADD LR4 LR4 {{ cr.block_rows }} ; INC LR11 1 ;;
    BLT.S LR4 {{ cr.weights_end }} block ;;
    HALT ;;
