{# Two coefficient planes retain precision while reading the input in place. #}
{% macro planes(scalar, first=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; SET LR15 {{ cr.rows }} ; SET LR8 CR0 ;;
{% if in0_d2 % (128 // in0_d3) != 0 and k % in0_d3 == 0 and in0_d2 % (k // in0_d3) == 0 %}
    SET LR12 {{ cr.boundary }} ;;
{% endif %}
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
{% if k % in0_d3 == 0 %}
    SET LR10 {{ cr.segments }} ;;
dot_segment:
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR1 LR3 ;;
    DEC LR1 1 ;;
{% for group in range((in0_d3 + 31) // 32) %}
{% for j in range([32, in0_d3 - group * 32] | min) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
{% endfor %}
{% endfor %}
    BNE LR3 {{ cr.headstep }} segment_no_wrap ;;
    SET LR3 CR0 ; INC LR11 1 ;;
segment_no_wrap:
    DEC LR10 1 ; BNE LR10 CR1 dot_segment ;;
{% else %}
dot:
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR10 1 ;;
    {{ planes('LR3') }}
    INC LR3 1 ; BNE LR3 {{ cr.width }} no_wrap ;;
    SET LR3 CR0 ; INC LR11 1 ;;
no_wrap:
    BNE LR10 CR0 dot ;;
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; SET LR8 LR3 ;;
{% if in0_d2 % (128 // in0_d3) != 0 and k % in0_d3 == 0 and in0_d2 % (k // in0_d3) == 0 %}
    DEC LR12 1 ; BNE LR12 CR1 no_head_boundary ;;
    SET LR12 {{ cr.boundary }} ; BEQ LR8 CR0 no_head_boundary ;;
    SET LR8 CR0 ; INC LR6 1 ;;
no_head_boundary:
{% endif %}
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
