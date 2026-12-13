{% macro mac(branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR3 1{{branch}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ; DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
tile:
    INC LR5 1 ; SET LR2 LR8 ; SET LR7 {{cr.chunks}} ;;
    LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ; DEC LR7 1 ;;
    DEC LR3 1 ; INC LR2 1 ;;
    {% if s0_k % 128 %}
    BEQ LR7 CR0 tail_chunk ;;
    {% endif %}
    SET LR9 {{cr.full_limit}} ;;
lane:
    {{mac(' ; BLT.S LR3 LR9 lane')}}
    BNE LR7 CR0 chunk ;;
    B finish ;;
    {% if s0_k % 128 %}
tail_chunk:
    SET LR9 {{cr.tail_limit}} ;;
tail_lane:
    {{mac(' ; BLT.S LR3 LR9 tail_lane')}}
    {% endif %}
finish:
    DEC LR6 1 ;;
    {% if s0_n % 128 %}
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    {% else %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    BNE LR6 CR0 tile ;;
    {% endif %}
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
