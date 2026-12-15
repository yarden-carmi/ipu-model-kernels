{# Preserve the seed's two coefficient digits, now with output channels
   on the multiply lanes. Select the input height lane in place. #}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set ip = (9 * in0_d3 + 127) // 128 + 4 %}
{% set ob = (cout + 127) // 128 %}
{% macro adjust(r,n) %}
{% for i in range(0,n|abs,255) %}
    {{'INC' if n > 0 else 'DEC'}} {{r}} {{[255,n|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro tap(b,y) %}
    {% set d = y-padding %}
    SET LR9 LR2 ; SET LR10 LR7 ; SET LR13 LR14 ;;
    {% if d %}
    {{'INC' if d > 0 else 'DEC'}} LR9 {{d|abs}} ; {{'INC' if d > 0 else 'DEC'}} LR13 {{d|abs}} ;;
    {% endif %}
    BLT.S LR13 CR0 skip_{{b}}_{{y}} ;;
    BGE.S LR13 {{cr.bounds}}.H skip_{{b}}_{{y}} ;;
    {% if d < 0 %}
    BGE.S LR9 CR0 lane_{{b}}_{{y}} ;;
    INC LR9 9 ; SUB LR10 LR10 {{cr.pitch}}.L ;;
    {% elif d > 0 %}
    BLT.S LR9 LR12 lane_{{b}}_{{y}} ;;
    DEC LR9 9 ; ADD LR10 LR10 {{cr.pitch}}.L ;;
    {% endif %}
lane_{{b}}_{{y}}:
    SET LR13 LR9 ; SET LR9 LR6 ;;
slot_{{b}}_{{y}}:
    BEQ LR13 CR0 chunk_{{b}}_{{y}} ;;
    ADD LR9 LR9 {{cr.bounds}}.L ; DEC LR13 1 ; B slot_{{b}}_{{y}} ;;
chunk_{{b}}_{{y}}:
    BLT.S LR9 LR15 chunk_done_{{b}}_{{y}} ;;
    DEC LR9 128 ; INC LR10 1 ; B chunk_{{b}}_{{y}} ;;
chunk_done_{{b}}_{{y}}:
    SET LR11 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
ic_{{b}}_{{y}}:
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ; BGE.S LR11 {{cr.last_ic}} tail_{{b}}_{{y}} ;;
    {# The residual uses the old R0, while the next channel loads into R0. #}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ADD LR10 LR10 {{cr.pitch}}.H ; LD.MULT R0 LR10 {{cr.in0}} ; INC LR11 1 ; B ic_{{b}}_{{y}} ;;
tail_{{b}}_{{y}}:
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
    B next_{{b}}_{{y}} ;;
skip_{{b}}_{{y}}:
    ADD LR8 LR8 {{cr.tapstep}}.L ;;
next_{{b}}_{{y}}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ; INC LR12 9 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
row:
    SET LR4 CR0 ;;
    {{adjust('LR4', -padding)}}
pixel:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    {% set b = 0 %}
output_block:
    SET LR6 LR4 ; SET LR7 LR3 ;;
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_x{{b}} ;;
    BGE.S LR6 {{cr.bounds}}.L skip_x{{b}} ;;
    {% for y in range(kh) %}{{tap(b,y)}}{% endfor %}
    B next_x{{b}} ;;
skip_x{{b}}:
    ADD LR8 LR8 {{cr.tapstep}}.H ;;
next_x{{b}}:
    INC LR6 1 ; SET LR13 LR4 ;;
    INC LR13 {{kw}} ;;
    BLT.S LR6 LR13 kx_{{b}} ;;
    {% if ob > 1 %}
    BEQ LR8 {{cr.last_weight}} last_block ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; B output_block ;;
last_block:
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    INC LR4 {{stride}} ;;
    BLT.S LR4 {{cr.ends}}.L pixel ;;
    INC LR14 {{stride}} ; INC LR2 {{stride}} ;;
    BLT.S LR2 LR12 next_row ;;
    DEC LR2 9 ; ADD LR3 LR3 {{cr.pitch}}.L ;;
next_row:
    BLT.S LR14 {{cr.ends}}.H row ;;
    HALT ;;
