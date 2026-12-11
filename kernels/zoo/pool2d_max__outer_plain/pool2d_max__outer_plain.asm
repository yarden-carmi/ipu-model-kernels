{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro tap(ky, kx, id) %}
    {% if padding %}
    SET LR10 LR3 ; INC LR10 {{ ky }} ; BLT.S LR10 CR0 skip_{{ id }} ;;
    BGE.S LR10 {{ cr.height }} skip_{{ id }} ;;
    SET LR10 LR2 ; INC LR10 {{ kx }} ; BLT.S LR10 CR0 skip_{{ id }} ;;
    BGE.S LR10 {{ cr.width }} skip_{{ id }} ;;
    {% endif %}
    SET LR6 LR5 ;;
    {% for i in range(ky) %}ADD LR6 LR6 {{ cr.row_step }} ;;{% endfor %}
    {% if kx %}INC LR6 {{ kx * chunks }} ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% if padding %}
    BNE LR8 CR0 more_{{ id }} ;;
    MULT.VE LR9 CR1 0 LR7 {{ cr.one }}.H {{ q }} ; ACC.MAX.FIRST ; INC LR8 1 ; BEQ CR0 CR0 skip_{{ id }} ;;
more_{{ id }}:
    {% endif %}
    MULT.VE LR9 CR1 0 LR7 {{ cr.one }}.H {{ q }} ; ACC.MAX{% if not padding and ky == 0 and kx == 0 %}.FIRST{% endif %} ;;
    {% if padding %}skip_{{ id }}:{% endif %}
{% endmacro %}
    SET LR1 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ; DEC LR11 {{ in0_d0 }} ;;
batch:
    SET LR0 LR15 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    ADD LR0 LR0 {{ cr.origin }} ; DEC LR3 {{ padding }} ; DEC LR14 {{ out0_d2 }} ;;
row:
    SET LR5 LR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    DEC LR2 {{ padding }} ; DEC LR13 {{ out0_d3 }} ;;
x_loop:
    {% if chunks > 1 %}
    SET LR12 CR0 ;;
chunk:
    {% endif %}
    SET LR4 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    {% if k == 2 and padding == 0 %}
    SET LR8 CR0 ;; INC LR8 128 ;;
    SET LR6 LR5 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR6 {{ chunks }} ;;
    MULT.VE LR9 CR1 0 LR7 {{ cr.one }}.H {{ q }} ; ACC.MAX.FIRST ; LD.MULT R1 LR6 {{ cr.in0 }} ;;
    ADD LR6 LR5 {{ cr.row_step }} ;;
    MULT.VE LR8 CR1 0 LR7 {{ cr.one }}.H {{ q }} ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR6 {{ chunks }} ;;
    MULT.VE LR9 CR1 0 LR7 {{ cr.one }}.H {{ q }} ; ACC.MAX ; LD.MULT R1 LR6 {{ cr.in0 }} ;;
    MULT.VE LR8 CR1 0 LR7 {{ cr.one }}.H {{ q }} ; ACC.MAX ;;
    {% else %}
    SET LR8 CR0 ;;
    {% for ky in range(k) %}{% for kx in range(k) %}{{ tap(ky, kx, ky ~ '_' ~ kx) }}{% endfor %}{% endfor %}
    {% endif %}
    {% if in0_d1 % 128 and chunks > 1 %}
    SET LR10 CR0 ;; INC LR10 {{ chunks - 1 }} ;; BLT.S LR12 LR10 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ; BEQ CR0 CR0 stored ;;
full_store:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if in0_d1 % 128 and chunks == 1 else cr.one ~ '.H' }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% if in0_d1 % 128 and chunks > 1 %}stored:{% endif %}
    {% if chunks > 1 %}
    INC LR5 1 ; INC LR12 1 ;; SET LR10 CR0 ;; INC LR10 {{ chunks }} ;; BLT.S LR12 LR10 chunk ;;
    DEC LR5 {{ chunks }} ;;
    {% endif %}
    ADD LR5 LR5 {{ cr.x_step }} ; INC LR2 {{ stride }} ; INC LR13 1 ;; BLT.S LR13 CR0 x_loop ;;
    ADD LR0 LR0 {{ cr.y_step }} ; INC LR3 {{ stride }} ; INC LR14 1 ;; BLT.S LR14 CR0 row ;;
    ADD LR15 LR15 {{ cr.batch_step }} ; INC LR11 1 ;; BLT.S LR11 CR0 batch ;;
    HALT ;;
