{# Stream four precision planes of each weight vector against one input lane. #}
{% macro mac(first=false, next=false) %}
    MULT.RC.VE LR0 {% if first %}CR1{% else %}LR3{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% if next %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ;;
    SET LR15 {{ cr.out0_d0 }} ;;
    DEC LR15 1 ;;
batch:
    SET LR7 {{ cr.out0_d1 }} ; SET LR8 CR0 ; SET LR12 CR0 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
    DEC LR9 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for p in range(4) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if p == 0 %}.FIRST{% endif %}{% if p < 3 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endif %} ;;
{% endfor %}
    INC LR4 1 ;;
    SET LR10 {{ cr.k }} ; ADD LR11 LR6 LR12 ; SET LR3 LR8 ;;
{% if k % in0_d3 == 0 and in0_d2 <= 256 %}
    SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR14 {{ in0_d3 }} ; INC LR13 {{ in0_d2 }} ;;
    SUB LR13 LR13 LR8 ;;
{% if in0_d2 > 128 %}
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S LR3 LR10 lane_ready ;;
    SUB LR3 LR3 LR10 ; INC LR11 1 ;;
lane_ready:
    SET LR10 {{ cr.k }} ;;
{% endif %}
{% endif %}
    DEC LR10 1 ;;
dot:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    ADD LR11 LR11 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for p in range(4) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if p < 3 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endif %} ;;
{% endfor %}
    INC LR4 1 ;;
{% if k % in0_d3 == 0 and in0_d2 <= 256 %}
    DEC LR14 1 ; BNE LR14 CR1 dot_continue ;;
    INC LR14 {{ in0_d3 }} ; SUB LR11 LR11 {{ cr.headstep }} ; INC LR3 1 ;;
    DEC LR13 1 ; BEQ LR13 CR1 head_wrap ;;
{% if in0_d2 > 128 %}
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BNE LR3 LR14 lane_no_wrap ;;
    SET LR3 CR0 ; INC LR11 1 ;;
lane_no_wrap:
    SET LR14 CR0 ;;
    INC LR14 {{ in0_d3 }} ;;
{% endif %}
    B dot_continue ;;
head_wrap:
{% if in0_d2 > 128 %}
    DEC LR11 1 ;;
{% endif %}
    INC LR13 {{ in0_d2 }} ;;
    SET LR3 CR0 ; ADD LR11 LR11 {{ cr.headstep }} ;;
dot_continue:
{% endif %}
    DEC LR10 1 ; BNE LR10 CR0 dot ;;
    DEC LR9 1 ; BEQ LR9 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR7 1 ;;
{% if k % in0_d3 == 0 and in0_d2 <= 256 %}
    SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR14 {{ k // in0_d3 }} ; INC LR13 {{ in0_d2 }} ;;
row_advance:
    INC LR8 1 ;;
    BNE LR8 LR13 row_advance_next ;;
    SET LR8 CR0 ; ADD LR12 LR12 {{ cr.headstep }} ;;
row_advance_next:
    DEC LR14 1 ; BNE LR14 CR1 row_advance ;;
{% else %}
    INC LR8 1 ; SET LR13 CR0 ;;
    INC LR13 128 ; BNE LR8 LR13 no_wrap ;;
    SET LR8 CR0 ; INC LR12 1 ;;
no_wrap:
{% endif %}
    BNE LR7 CR0 row ;;
    ADD LR6 LR6 {{ cr.batchstep }} ; DEC LR15 1 ; BNE LR15 CR0 batch ;;
    HALT ;;
