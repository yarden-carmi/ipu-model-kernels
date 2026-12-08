{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set unroll = 16 %}

{# Load one weight digit ahead, keeping the activation chunk in the cyclic slot. #}
{% macro tap(tag) %}
{% if chunks > 1 %}
    SET LR12 {{ cr.hw }}.H ; SET LR9 LR8 ;;
chunk_{{tag}}:
{% endif %}
    SET LR11 {{ cr.tail }}.H ; LD.MULT.CYCLIC {{ 'LR9' if chunks > 1 else 'LR8' }} {{ cr.in0 }} LR15 {% if chunks == 1 %}; INC LR8 1{% endif %} ;;
dot_{{tag}}:
{% for i in range(unroll) %}
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR11 {{ ds }} ; INC LR11 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.weights }} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR11 {{ ds }} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.weights }} {% if i == unroll-1 %}; BLT.S LR11 LR10 dot_{{tag}}{% endif %} ;;
{% endfor %}
{% if chunks > 1 %}
    DEC LR12 1 ; INC LR9 1 ; BGT.S LR12 CR1 chunk_{{tag}} ;;
{% endif %}
{% endmacro %}

    DEC LR13 1 ;;
    INC LR10 {{ 127 if blocks > 1 else padded - 1 }} ;;
{% set retreat = padding * (in0_d3 + 1) * chunks + (1 if chunks == 1 else 0) %}
{% for step in range(0, retreat, 255) %}
    DEC LR1 {{ [255, retreat - step] | min }} ;;
{% endfor %}
{% if padding %}
    DEC LR0 {{ padding }} ;;
{% endif %}
y_loop:
    SET LR2 {{ cr.tail ~ '.H' if padding else 'CR0' }} ;;
x_loop:
    SET LR4 CR0 ; SET LR3 CR0 ;;
block:
    LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; SET LR5 LR0 ; SET LR6 LR1 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR4 1 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.weights }} {% if kh > 1 %}; SET LR7 CR0{% endif %} ;;
{% if kh > 1 %}
row:
{% endif %}
{% if padding %}
    BLT.S LR5 CR0 skip_row ;;
    BGE.S LR5 {{ cr.hw }}.L skip_row ;;
{% if kw == 1 %}
    BLT.S LR2 CR0 skip_row ;;
    BGE.S LR2 {{ cr.full }}.H skip_row ;;
{% endif %}
{% endif %}
    SET LR8 LR6 {% if padding and kw > 1 %}; BLT.S LR2 CR0 skip_left{% endif %} ;;
{% for k in range(kw) %}
{% if padding and k == 2 %}
    BGE.S LR2 LR14 right_only_skip ;;
{% endif %}
    {{ tap(k) }}
{% if k == 0 and kw > 1 %}
{% if chunks > 1 %}    INC LR8 {{ chunks }} ;;{% endif %}
center:
{% elif k == 1 and kw > 1 %}
{% if chunks > 1 %}    INC LR8 {{ chunks }} ;;{% endif %}
{% endif %}
{% endfor %}
row_done:
{% if kh > 1 %}
    INC LR5 1 ; INC LR7 1 ; ADD LR6 LR6 {{ cr.row_step }} ; BLT.S LR7 {{ cr.k_last }}.L row ;;
{% endif %}
{% if blocks > 1 %}
    INC LR3 1 ; BGE.S LR3 {{ cr.k_last }}.H final_block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR13 ; INC LR13 1 ; B block ;;
final_block:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR13 ; INC LR13 1 ; INC LR2 {{ stride }} ; INC LR1 {{ stride * chunks }} ; BLT.S LR2 {{ cr.xend }} x_loop ;;
    INC LR0 {{ stride }} ; ADD LR1 LR1 {{ cr.row_weights }}.H ; BLT.S LR0 {{ cr.yend }} y_loop ;;
    HALT ;;
{% if padding and kw > 1 %}
skip_left:
    INC LR8 {{ chunks }} ; ADD LR4 LR4 {{ cr.panel }}.L ; LD.MULT R0 LR4 {{ cr.weights }} ; B center ;;
right_only_skip:
    ADD LR4 LR4 {{ cr.panel }}.L ; LD.MULT R0 LR4 {{ cr.weights }} ; B row_done ;;
{% endif %}
{% if padding %}
skip_row:
    ADD LR4 LR4 {{ cr.row_weights }}.L ; LD.MULT R0 LR4 {{ cr.weights }} ; B row_done ;;
{% endif %}
