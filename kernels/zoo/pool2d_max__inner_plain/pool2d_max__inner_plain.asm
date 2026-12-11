{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set cap = [out0_d2, [1, 128 // out0_d3] | max] | min %}
{% set op = (cap if out0_d2 % cap == 0 else 1) - (1 if out0_d3 == 32 and out0_d2 % 4 == 0 and out0_d1 <= 96 else 0) %}
{% if k == 2 and stride == 2 and padding == 0 and out0_d3 <= 128 and op <= 32 %}
{% macro output_row(tag) %}
    SET LR5 LR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    ADD LR6 LR5 {{ cr.row_step }} ; SET LR8 CR0 ;;
    INC LR8 1 ;;
pixel_new_{{ tag }}:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; INC LR10 1 ;;
    INC LR4 1 ; INC LR9 2 ; INC LR8 2 ;;
    {% if in0_d3 > 128 %}
    SET LR12 CR0 ;; INC LR12 128 ;; BLT.S LR9 LR12 no_wrap_new_{{ tag }} ;;
    DEC LR9 128 ; INC LR5 1 ; INC LR6 1 ;;
    DEC LR8 128 ;;
no_wrap_new_{{ tag }}:
    {% endif %}
    SET LR12 CR0 ;; INC LR12 {{ out0_d3 }} ;; BLT.S LR10 LR12 pixel_new_{{ tag }} ;;
    ADD LR0 LR0 {{ cr.y_step }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR13 CR0 ;;
channel_new:
    SET LR11 CR0 ;;
group_new:
    SET LR4 CR0 ;;
    {% for i in range(op) %}{{ output_row(i) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR11 1 ;;
    SET LR8 CR0 ;; INC LR8 {{ out0_d2 // op }} ;; BLT.S LR11 LR8 group_new ;;
    ADD LR0 LR0 {{ cr.batch_step }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.last_channel }} channel_new ;;
    HALT ;;
{% else %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro tap(ky, kx, id) %}
    {% if padding %}
    SET LR10 LR3 ; {% if ky %}INC LR10 {{ ky }} ;{% endif %} BLT.S LR10 CR0 skip_{{ id }} ;;
    SET LR15 CR0 ;; INC LR15 {{ h }} ;; BGE.S LR10 LR15 skip_{{ id }} ;;
    SET LR10 LR2 ; {% if kx %}INC LR10 {{ kx }} ;{% endif %} BLT.S LR10 CR0 skip_{{ id }} ;;
    SET LR15 CR0 ;; INC LR15 {{ w }} ;; BGE.S LR10 LR15 skip_{{ id }} ;;
    {% endif %}
    SET LR6 LR5 ;;
    {% for i in range(ky) %}ADD LR6 LR6 {{ cr.row_step }} ;;{% endfor %}
    {% if kx %}INC LR6 {{ kx * chunks }} ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% if padding %}
    BNE LR8 CR0 more_{{ id }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; INC LR8 1 ; B skip_{{ id }} ;;
more_{{ id }}:
    {% endif %}
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX{% if not padding and ky == 0 and kx == 0 %}.FIRST{% endif %} LR4 {{ cr.one }}.L ;;
    {% if padding %}skip_{{ id }}:{% endif %}
{% endmacro %}

    SET LR1 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR9 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR0 LR12 ; SET LR11 CR0 ; SET LR1 CR0 ;;
    {% for i in range((out0_d3 + 127) // 128) %}ADD LR1 LR1 LR13 ;;{% endfor %}
batch:
    SET LR0 LR12 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    {% if padding %}DEC LR3 {{ padding }} ;;{% endif %}
row:
    SET LR2 CR0 ; SET LR5 LR0 ;;
    {% if padding %}
    DEC LR2 {{ padding }} ;;
    {% for i in range(padding) %}SUB LR5 LR5 {{ cr.row_step }} ;;{% endfor %}
    {% for i in range(padding * chunks) %}DEC LR5 1 ;;{% endfor %}
    {% endif %}
    {% for b in range((out0_d3 + 127) // 128) %}
    SET LR4 CR0 ;;
    {% if k == 2 and padding == 0 %}
    SET LR6 LR5 ; SET LR10 CR0 ;; INC LR10 {{ [128, out0_d3 - b * 128] | min - 1 }} ;;
    {% endif %}
pixel_{{ b }}:
    {% if k == 2 and padding == 0 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; INC LR6 {{ chunks }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; ADD LR6 LR5 {{ cr.row_step }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; INC LR6 {{ chunks }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; ADD LR6 LR5 {{ cr.x_step }} ; ADD LR5 LR5 {{ cr.x_step }} ;;
    INC LR4 1 ; BLT.S LR4 LR10 pixel_{{ b }} ;;
    {% else %}
    {% if padding %}SET LR8 CR0 ;;{% endif %}
    {% for ky in range(k) %}{% for kx in range(k) %}{{ tap(ky, kx, b ~ '_' ~ ky ~ '_' ~ kx) }}{% endfor %}{% endfor %}
    {% endif %}
    {% if not (k == 2 and padding == 0) %}
    ADD LR5 LR5 {{ cr.x_step }} ; INC LR2 {{ stride }} ; INC LR4 1 ;;
    SET LR10 CR0 ;; INC LR10 {{ [128, out0_d3 - b * 128] | min }} ;; BLT.S LR4 LR10 pixel_{{ b }} ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full if out0_d3 - b * 128 >= 128 else cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% endfor %}
    ADD LR1 LR1 {{ cr.out_row_skip }} ;; ADD LR0 LR0 {{ cr.y_step }} ; INC LR3 {{ stride }} ; INC LR14 1 ; BLT.S LR14 {{ cr.last_y }} row ;;
    ADD LR12 LR12 {{ cr.batch_step }} ; INC LR11 1 ; SET LR10 CR0 ;; INC LR10 {{ in0_d0 }} ;; BLT.S LR11 LR10 batch ;;
    {% for i in range(in0_d0) %}SUB LR12 LR12 {{ cr.batch_step }} ;;{% endfor %}
    INC LR9 1 ; INC LR13 1 ;;
    {% if in0_d1 > 128 %}
    SET LR10 CR0 ;; INC LR10 128 ;; BLT.S LR9 LR10 no_wrap ;;
    SET LR9 CR0 ; INC LR12 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR13 {{ cr.last_channel }} channel ;;
    HALT ;;
{% endif %}
