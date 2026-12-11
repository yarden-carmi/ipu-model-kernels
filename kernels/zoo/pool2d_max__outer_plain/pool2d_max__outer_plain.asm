{% set chunks = (in0_d1 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR14 CR0 ;;
chunk:
    SET LR15 LR0 ; SET LR11 CR0 ; SET LR3 CR0 ;;
    {% if padding %}DEC LR3 {{ padding }} ; SUB LR15 LR15 {{ cr.last_y }} ;;{% endif %}
row:
    SET LR5 LR15 ; SET LR12 CR0 ; SET LR2 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
pixel:
    {% if k == 2 and padding == 0 %}
    SET LR9 CR0 ; SET LR6 LR5 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    {% macro fasttap(first, step) %}
    MULT.RC.VE LR9 CR1 0 LR9 {{ cr.full }}.L {{ q }} ; ACC.MAX{% if first %}.FIRST{% endif %}{% if step == 1 %} ; INC LR6 {{ chunks }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9{% elif step == 2 %} ; ADD LR6 LR5 {{ cr.x_step }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9{% endif %} ;;
    {% endmacro %}
    {{ fasttap(true, 1) }}
    {{ fasttap(false, 2) }}
    {{ fasttap(false, 1) }}
    {{ fasttap(false, 0) }}
    {% else %}
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR6 LR5 ;;
ky_loop:
    SET LR10 CR0 ;;
kx_loop:
    {% if padding %}
    ADD LR7 LR3 LR8 ;; BLT.S LR7 CR0 skip ;;
    SET LR9 CR0 ;; INC LR9 {{ in0_d2 }} ;; BGE.S LR7 LR9 skip ;;
    ADD LR7 LR2 LR10 ;; BLT.S LR7 CR0 skip ;;
    SET LR9 CR0 ;; INC LR9 {{ in0_d3 }} ;; BGE.S LR7 LR9 skip ;;
    {% endif %}
    SET LR9 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    BNE LR4 CR0 more ;;
    MULT.RC.VE LR9 CR1 0 LR9 {{ cr.full }}.L {{ q }} ; ACC.MAX.FIRST ; INC LR4 1 ; B skip ;;
more:
    MULT.RC.VE LR9 CR1 0 LR9 {{ cr.full }}.L {{ q }} ; ACC.MAX ;;
skip:
    ADD LR6 LR6 {{ cr.x_step }} ; INC LR10 1 ;;
    SET LR9 CR0 ;; INC LR9 {{ k }} ;; BLT.S LR10 LR9 kx_loop ;;
    SUB LR6 LR6 {{ cr.y_step }} ; INC LR8 1 ;;
    BLT.S LR8 LR9 ky_loop ;;
    {% endif %}
    {% if chunks > 1 %}
    SET LR9 CR0 ;; INC LR9 {{ chunks - 1 }} ;; BNE LR14 LR9 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ; B stored ;;
store_full:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    {% if chunks > 1 %}stored:{% endif %}
    INC LR1 {{ chunks }} ; ADD LR5 LR5 {{ cr.row_step }} ; INC LR2 {{ stride }} ;;
    INC LR12 1 ;;
    SET LR9 CR0 ;; INC LR9 {{ out0_d3 }} ;; BLT.S LR12 LR9 pixel ;;
    INC LR15 {{ stride * chunks }} ; INC LR3 {{ stride }} ; INC LR11 1 ;;
    SET LR9 CR0 ;; INC LR9 {{ out0_d2 }} ;; BLT.S LR11 LR9 row ;;
    INC LR14 1 ; INC LR0 1 ;;
    {% if chunks > 1 %}
    SUB LR1 LR1 {{ cr.batch_step }} ;;
    SET LR9 CR0 ;; INC LR9 {{ chunks }} ;; BLT.S LR14 LR9 chunk ;;
    ADD LR1 LR1 {{ cr.last_channel }} ;;
    {% endif %}
    ADD LR0 LR0 {{ cr.out_row_skip }} ; INC LR13 1 ;;
    SET LR9 CR0 ;; INC LR9 {{ in0_d0 }} ;; BLT.S LR13 LR9 batch ;;
    HALT ;;
