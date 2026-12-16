{% set pack = [1, 128 // out0_d1] | max %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
height_loop:
    SET LR14 CR0 ;;
group_loop:
    SET LR15 CR0 ;;
pixel_loop:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    {% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    {% endfor %}
    SET LR2 LR12 ; SET LR6 {{cr.s0_k}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
kloop:
    {% for i in range(4) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD {% if not loop.last %}; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1{% else %}; DEC LR6 1{% endif %} ;;
    {% endfor %}
    BEQ LR6 CR0 kdone ;;
    ADD LR2 LR2 {{cr.plane}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ; B kloop ;;
kdone:
    LD.MULT R0 LR11 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR15 ;;
    INC LR11 1 ; INC LR13 1 ; INC LR14 1 ;;
    INC LR15 1 ;;
    {{number('LR7', out0_d3)}}
    BEQ LR14 LR7 pack_rows ;;
    {{number('LR7', pack)}}
    BLT.S LR15 LR7 pixel_loop ;;
    B pack_rows ;;
pack_rows:
    SET LR3 CR0 ; SET LR5 CR0 ;;
gather_row:
    SET LR4 CR0 ; LD.MULT R0 LR3 {{cr.tmp}} ;;
gather_channel:
    MULT.EE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
    INC LR4 1 ; INC LR5 1 ;;
    {{number('LR7', out0_d1)}}
    BLT.S LR4 LR7 gather_channel ;;
    INC LR3 1 ;;
    BLT.S LR3 LR15 gather_row ;;
    {{number('LR7', out0_d3)}}
    BEQ LR14 LR7 last_group ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outfull}}.L {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
    INC LR10 1 ; B group_loop ;;
last_group:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
    INC LR10 1 ;;
    INC LR12 1 ; SET LR13 CR0 ;;
    INC LR8 1 ;;
    {{number('LR7', 2)}}
    BLT.S LR8 LR7 row_done ;;
    SET LR8 CR0 ; B height_next ;;
row_done:
    DEC LR12 1 ;;
    {{number('LR13', in0_d3)}}
height_next:
    INC LR9 1 ;;
    {{number('LR7', in0_d2)}}
    BLT.S LR9 LR7 height_loop ;;
    HALT ;;
