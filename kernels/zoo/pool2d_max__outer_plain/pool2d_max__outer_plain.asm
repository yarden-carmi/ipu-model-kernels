{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro tap(ky, kx, id) %}
    {% if padding == 0 %}
    SET LR6 LR5 ;;
    {% for i in range(ky) %}ADD LR6 LR6 {{ cr.row_step }} ;;{% endfor %}
    {% if kx %}INC LR6 {{ kx * chunks }} ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX{% if ky == 0 and kx == 0 %}.FIRST{% endif %} LR4 {{ cr.one }}.L ;;
    {% else %}
    SET LR10 LR3 ;;
    {% if ky %}INC LR10 {{ ky }} ; {% endif %}BLT.S LR10 CR0 skip_{{ id }} ;;
    BGE.S LR10 {{ cr.height }} skip_{{ id }} ;;
    SET LR10 LR2 ;;
    {% if kx %}INC LR10 {{ kx }} ; {% endif %}BLT.S LR10 CR0 skip_{{ id }} ;;
    BGE.S LR10 {{ cr.width }} skip_{{ id }} ;;
    SET LR6 LR5 ;;
    {% for i in range(ky) %}ADD LR6 LR6 {{ cr.row_step }} ;;{% endfor %}
    {% if kx %}INC LR6 {{ kx * chunks }} ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    BNE LR8 CR0 more_{{ id }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; INC LR8 1 ; BEQ CR0 CR0 skip_{{ id }} ;;
more_{{ id }}:
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
skip_{{ id }}:
    {% endif %}
{% endmacro %}
{% macro block(b, count) %}
    SET LR4 CR0 ;;
y_{{ b }}:
    {% if k == 2 and padding == 0 %}
    SET LR6 LR5 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR6 {{ chunks }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; LD.MULT R1 LR6 {{ cr.in0 }} ;;
    ADD LR6 LR5 {{ cr.row_step }} ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR6 {{ chunks }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R1 LR6 {{ cr.in0 }} ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
    {% else %}
    SET LR8 CR0 ;;
    {% for ky in range(k) %}{% for kx in range(k) %}{{ tap(ky, kx, b ~ '_' ~ ky ~ '_' ~ kx) }}{% endfor %}{% endfor %}
    {% endif %}
    SET LR10 CR0 ;;
    INC LR10 {{ count }} ;;
    INC LR4 1 ; INC LR3 {{ stride }} ; ADD LR5 LR5 {{ cr.y_step }} ;;
    BLT.S LR4 LR10 y_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if count < 128 else cr.one ~ '.H' }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR9 CR0 ; SET LR7 CR0 ;;
    DEC LR13 {{ channels }} ; DEC LR1 1 ;;
channel:
    {% if k == 2 and padding == 0 %}SET LR8 LR9 ;; INC LR8 128 ;;{% endif %}
    SET LR15 LR12 ; SET LR11 CR0 ;;
    DEC LR11 {{ in0_d0 }} ;;
batch:
    SET LR0 LR15 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    SUB LR14 LR14 {{ cr.out_width }} ; ADD LR0 LR0 {{ cr.origin }} ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
x_loop:
    SET LR5 LR0 ; SET LR3 CR0 ;;
    {% if padding %}DEC LR3 {{ padding }} ;;{% endif %}
    {% for b in range((out0_d2 + 127) // 128) %}{{ block(b, [128, out0_d2 - b * 128] | min) }}{% endfor %}
    ADD LR0 LR0 {{ cr.x_step }} ; INC LR2 {{ stride }} ; INC LR14 1 ;;
    BLT.S LR14 CR0 x_loop ;;
    ADD LR15 LR15 {{ cr.batch_step }} ; INC LR11 1 ;;
    BLT.S LR11 CR0 batch ;;
    INC LR9 1 ; INC LR13 1 ;;
    BLT.S LR13 CR0 channel ;;
    HALT ;;
