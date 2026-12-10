{% macro planes(scalar, first=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{scalar}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR8 {{cr.rows}} ; SET LR9 CR0 ; SET LR11 CR0 ;;
    INC LR9 128 ;;
    SET LR10 LR9 ;;
    DEC LR10 1 ;;
row:
    SET LR3 {{cr.tiles}} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    {{planes('CR1', true)}}
{% if s0_k % 128 == 0 and in0_d3 <= 128 and in0_d3 * (128 // in0_d3) == 128 and in0_d2 % (128 // in0_d3) == 0 %}
    SET LR5 LR6 ; SET LR7 {{cr.chunks}} ;;
    DEC LR5 1 ;;
segment:
    SET LR1 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    DEC LR1 1 ;;
fast_dot:
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; BNE LR1 LR10 fast_dot ;;
    DEC LR7 1 ; BNE LR7 CR1 segment ;;
    INC LR5 1 ; SET LR1 CR0 ;;
{% else %}
    SET LR5 LR6 ; SET LR1 LR11 ; SET LR7 {{cr.s0_k}} ;;
dot:
    LD.MULT R0 LR5 {{cr.in0}} ; DEC LR7 1 ;;
    {{planes('LR1')}}
    INC LR1 1 ;;
    BNE LR1 LR9 nowrap ;;
    SET LR1 CR0 ; INC LR5 1 ;;
nowrap:
    BNE LR7 CR0 dot ;;
{% endif %}
    LD.MULT.CYCLIC LR2 {{cr.in1}} LR0 ; DEC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; BEQ LR3 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B advance ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR6 LR5 ; SET LR11 LR1 ;;
    INC LR2 1 ;;
    DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
advance:
    INC LR2 1 ; B tile ;;
