{# Preserve the seed's two coefficient digits, now with output channels
   on the multiply lanes. Select the input height lane in place. #}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set ip = (in0_d2 + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% macro adjust(r,n) %}
{% for i in range(0,n|abs,255) %}
    {{'INC' if n > 0 else 'DEC'}} {{r}} {{[255,n|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro tap(b,y) %}
    {% set d = y-padding %}
    {% if cin % 128 == 0 %}
    SET LR9 CR0 ; SET LR10 LR7 ; SET LR13 LR14 ;;
    {% if d %}
    {{adjust('LR10', d * (cin // 128))}}
    {{'INC' if d > 0 else 'DEC'}} LR13 {{d|abs}} ;;
    {% endif %}
    BLT.S LR13 CR0 skip_{{b}}_{{y}} ;;
    BGE.S LR13 {{cr.bounds}}.H skip_{{b}}_{{y}} ;;
    SET LR11 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
ic_{{b}}_{{y}}:
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; BGE.S LR11 {{cr.last_ic}} tail_{{b}}_{{y}} ;;
    INC LR11 1 ; INC LR9 1 ;;
    BLT.S LR9 LR12 ic_{{b}}_{{y}} ;;
    SET LR9 CR0 ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.in0}} ; B ic_{{b}}_{{y}} ;;
tail_{{b}}_{{y}}:
    B next_{{b}}_{{y}} ;;
skip_{{b}}_{{y}}:
    ADD LR8 LR8 {{cr.tapstep}}.L ;;
next_{{b}}_{{y}}:
    {% elif cin == 64 %}
    SET LR9 LR2 ; SET LR10 LR7 ; SET LR13 LR14 ;;
    {{adjust('LR9', d * 64)}}
    {{adjust('LR13', d)}}
    BLT.S LR13 CR0 skip_{{b}}_{{y}} ;;
    BGE.S LR13 {{cr.bounds}}.H skip_{{b}}_{{y}} ;;
    BGE.S LR9 CR0 nonnegative_{{b}}_{{y}} ;;
    INC LR9 128 ; DEC LR10 1 ;;
nonnegative_{{b}}_{{y}}:
    BLT.S LR9 LR12 lane64_{{b}}_{{y}} ;;
    DEC LR9 128 ; INC LR10 1 ;;
lane64_{{b}}_{{y}}:
    SET LR11 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
ic64_{{b}}_{{y}}:
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; BGE.S LR11 {{cr.last_ic}} next_{{b}}_{{y}} ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ; B ic64_{{b}}_{{y}} ;;
    B next_{{b}}_{{y}} ;;
skip_{{b}}_{{y}}:
    ADD LR8 LR8 {{cr.tapstep}}.L ;;
next_{{b}}_{{y}}:
    {% else %}
    SET LR9 LR2 ; SET LR10 LR7 ; SET LR13 LR14 ;;
    {% if d %}
    {{'INC' if d > 0 else 'DEC'}} LR9 {{d|abs}} ; {{'INC' if d > 0 else 'DEC'}} LR13 {{d|abs}} ;;
    {% endif %}
    BLT.S LR13 CR0 skip_{{b}}_{{y}} ;;
    BGE.S LR13 {{cr.bounds}}.H skip_{{b}}_{{y}} ;;
    {% if ip > 1 and d < 0 %}
    BGE.S LR9 CR0 lane_{{b}}_{{y}} ;;
    INC LR9 128 ; DEC LR10 1 ;;
    {% elif ip > 1 and d > 0 %}
    BLT.S LR9 LR12 lane_{{b}}_{{y}} ;;
    DEC LR9 128 ; INC LR10 1 ;;
    {% endif %}
lane_{{b}}_{{y}}:
    SET LR11 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
ic_{{b}}_{{y}}:
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ; BGE.S LR11 {{cr.last_ic}} tail_{{b}}_{{y}} ;;
    {# The packed input advances by one height plane per channel. #}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ;;
    {{adjust('LR10', in0_d2 // 128)}}
    {{adjust('LR9', in0_d2 % 128)}}
    {% if in0_d2 % 128 %}
    BLT.S LR9 LR12 channel_{{b}}_{{y}} ;;
    DEC LR9 128 ; INC LR10 1 ;;
channel_{{b}}_{{y}}:
    {% endif %}
    LD.MULT R0 LR10 {{cr.in0}} ; B ic_{{b}}_{{y}} ;;
tail_{{b}}_{{y}}:
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
    B next_{{b}}_{{y}} ;;
skip_{{b}}_{{y}}:
    ADD LR8 LR8 {{cr.tapstep}}.L ;;
next_{{b}}_{{y}}:
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ; INC LR12 128 ;;
row:
    {% if cin % 128 == 0 or cout == 64 %}
    SET LR1 CR0 ;;
    {% if cout == 64 %}ADD LR1 LR1 LR14 ;;{% else %}{% for i in range(ob) %}ADD LR1 LR1 LR2 ;;{% endfor %}{% endif %}
    DEC LR1 1 ;;
    {% endif %}
    SET LR4 CR0 ; SET LR15 LR3 ;;
    {{adjust('LR4', -padding)}}
    {{adjust('LR15', -padding * ((cin * in0_d2 + 127) // 128))}}
pixel:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    {% set b = 0 %}
output_block:
    SET LR6 LR4 ; SET LR7 LR15 ;;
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
    INC LR6 1 ; ADD LR7 LR7 {{cr.pitch}}.L ; SET LR13 LR4 ;;
    INC LR13 {{kw}} ;;
    BLT.S LR6 LR13 kx_{{b}} ;;
    {% if ob > 1 %}
    BEQ LR8 {{cr.last_weight}} last_block ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; B output_block ;;
last_block:
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{iq if cout == 64 else oq}} {{cr.scratch_base if cout == 64 else cr.out0}} LR1 ; INC LR1 1 ;;
    {% if cin % 128 == 0 or cout == 64 %}
    {{adjust('LR1', (((out0_d2 + 3) // 4) * 4 - 1) * ob)}}
    {% endif %}
    INC LR4 {{stride}} ; ADD LR15 LR15 {{cr.xstep}}.L ;;
    BLT.S LR4 {{cr.ends}}.L pixel ;;
    INC LR14 {{stride}} ; INC LR2 {{1 if cin % 128 == 0 else 64 * stride if cin == 64 else stride}} ;;
    {% if cin % 128 == 0 %}
    {{adjust('LR3', stride * (cin // 128))}}
    {% endif %}
    {% if ip > 1 or cin == 64 %}
    BLT.S LR2 LR12 next_row ;;
    DEC LR2 128 ; INC LR3 1 ;;
next_row:
    {% endif %}
    BLT.S LR14 {{cr.ends}}.H row ;;
    {% if (cin % 128 == 0 or cout == 64) and out0_d2 % 4 %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
    {{adjust('LR1', out0_d2 * ob - 1)}}
    SET LR5 CR0 ;;
    {{adjust('LR5', out0_d3 - 1)}}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
clear_padding:
    {% for i in range((4 - out0_d2 % 4) * ob) %}
    ACTIVATE.QUANTIZE {{act_out0}} CR0.L {{iq if cout == 64 else oq}} {{cr.scratch_base if cout == 64 else cr.out0}} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {{adjust('LR1', out0_d2 * ob)}}
    INC LR4 1 ; BLT.S LR4 LR5 clear_padding ;;
    {% endif %}
    {% if cout == 64 %}
    {# Pack two successive height rows into the channel lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR0 1 ; DEC LR1 1 ; INC LR4 2 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {{adjust('LR6', out0_d3)}}
    {{adjust('LR7', ((out0_d2 + 3) // 4) * 2 - 1)}}
pack_count:
    ADD LR5 LR5 LR6 ; DEC LR7 1 ; BNZ LR7 pack_count ;;
    DEC LR5 2 ;;
pack_output:
    LD.MULT.CYCLIC LR0 {{cr.scratch_base}} LR2 ; INC LR0 1 ;;
    MULT.RC.VE LR2 CR1 0 LR2 {{ds}} {{iq}} ; ACC.STRIDE 64 off on LR3 ; LD.MULT.CYCLIC LR0 {{cr.scratch_base}} LR2 ; INC LR0 1 ;;
    MULT.RC.VE LR2 CR1 0 LR2 {{ds}} {{iq}} ; ACC.STRIDE 64 off on LR4 ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; BLT.S LR1 LR5 pack_output ;;
    {% endif %}
    HALT ;;
