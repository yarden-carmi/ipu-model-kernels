{# Preserve the seed's two coefficient digits, now with output channels
   on the multiply lanes. Select the input height lane in place. #}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.output_dims ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set ip = (9 * in0_d3 + 127) // 128 + 4 %}
{% set ob = (cout + 127) // 128 %}
{% set nd = 2 %}
{% set wd = 4 %}
{% macro adjust(r,n) %}
{% for i in range(0,n|abs,255) %}
    {{'INC' if n > 0 else 'DEC'}} {{r}} {{[255,n|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro save_tmp(tag) %}
    {% if true %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.gather_limits}}.H {{cr.tmp}} LR1 ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.SUB ; INC LR1 1 ;;
    {% for digit in range(1) %}
    ACTIVATE.QUANTIZE identity {{ds}} {{cr.output_dims}}.H {{cr.tmp}} LR1 ;;
    {% if not loop.last %}
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.output_dims}}.H ; ACC.SUB ; INC LR1 1 ;;
    {% endif %}
    {% endfor %}
    {% else %}
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{cr.gather_limits}}.H {{cr.tmp}} LR1 ; INC LR1 1 ;;
    {% endif %}
{% endmacro %}
{% macro tap(b,y) %}
    {% set d = y-padding %}
    SET LR10 CR0 ; SET LR13 LR14 ; SET LR9 LR6 ;;
    {% if d %}
    {{'INC' if d > 0 else 'DEC'}} LR13 {{d|abs}} ;;
    {% endif %}
    BLT.S LR13 CR0 skip_{{b}}_{{y}} ;;
    BGE.S LR13 {{cr.bounds}}.H skip_{{b}}_{{y}} ;;
input_y_{{b}}_{{y}}:
    BLT.S LR13 CR1 input_x_{{b}}_{{y}} ;;
    BEQ LR13 CR1 input_y_odd_{{b}}_{{y}} ;;
    ADD LR10 LR10 {{cr.pitch}}.L ; DEC LR13 2 ; B input_y_{{b}}_{{y}} ;;
input_y_odd_{{b}}_{{y}}:
    ADD LR9 LR9 {{cr.bounds}}.L ;;
input_x_{{b}}_{{y}}:
    BLT.S LR9 LR12 input_x_done_{{b}}_{{y}} ;;
    DEC LR9 128 ; INC LR10 1 ; B input_x_{{b}}_{{y}} ;;
input_x_done_{{b}}_{{y}}:
    SET LR11 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% if false %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
    {% else %}
ic_{{b}}_{{y}}:
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ; BGE.S LR11 {{cr.last_ic}}.L tail_{{b}}_{{y}} ;;
    {% if wd > 2 %}
    {# The residual uses the old R0, while the next channel loads into R0. #}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% for i in range(wd - 4) %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% endfor %}
    {% endif %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ; INC LR11 1 ; ADD LR10 LR10 {{cr.pitch}}.H ;;
    LD.MULT R0 LR10 {{cr.in0}} ; B ic_{{b}}_{{y}} ;;
tail_{{b}}_{{y}}:
    {% if wd > 2 %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% for i in range(wd - 4) %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% endfor %}
    {% endif %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
    {% endif %}
    B next_{{b}}_{{y}} ;;
skip_{{b}}_{{y}}:
    ADD LR8 LR8 {{cr.tapstep}}.L ;;
next_{{b}}_{{y}}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ; INC LR12 128 ; SET LR15 CR0 ;;
    SET LR4 CR0 ;;
    {{adjust('LR4', -padding)}}
row:
    SET LR14 CR0 ; SET LR3 CR0 ;;
pixel:
    SET LR15 LR3 ;;
    SET LR1 CR0 ; SET LR2 LR14 ;; DEC LR1 1 ;;
out_addr_y:
    BEQ LR2 CR0 out_addr_x_start ;;
    {{adjust('LR1', out0_d3 * ob)}}
    DEC LR2 {{stride}} ; B out_addr_y ;;
out_addr_x_start:
    SET LR2 LR4 ;; {{adjust('LR2', padding)}}
out_addr_x:
    BEQ LR2 CR0 out_addr_done ;;
    INC LR1 {{ob}} ; DEC LR2 {{stride}} ; B out_addr_x ;;
out_addr_done:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    {% set b = 0 %}
output_block:
    SET LR6 LR4 ; SET LR7 LR15 ;;
    LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% if wd > 2 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% for i in range(wd - 4) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ; INC LR8 1 ;;
    {% endfor %}
    {% endif %}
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
    BEQ LR8 {{cr.last_weight}}.L last_block ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    B output_block ;;
last_block:
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    INC LR14 {{stride}} ;;
    {% for i in range(stride) %}ADD LR3 LR3 {{cr.pitch}}.H ;;{% endfor %}
    BLT.S LR14 {{cr.ends}}.H pixel ;;
    INC LR4 {{stride}} ;;
    BLT.S LR4 {{cr.ends}}.L row ;;
    HALT ;;
packed_output:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ; INC LR10 128 ;;
    {{adjust('LR11', cout)}}
    {{adjust('LR12', out0_d2)}}
    {{adjust('LR13', out0_d3)}}
out_channel:
    SET LR4 CR0 ; SET LR5 CR0 ;;
out_group:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
out_slot:
    BGE.S LR4 LR12 out_group_end ;;
    SET LR6 CR0 ; ADD LR0 LR2 LR5 ;;
out_pixel:
    SET LR15 CR0 ; LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.EE LR3 CR1 0 LR15 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ; INC LR0 1 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.EE LR3 CR1 0 LR15 {{ds}} {{cr.output_dims}}.H ; AGG.SUM LR9 {{cr.last_ic}}.H ;;
    {{adjust('LR0', out0_d2 * ob * 2 - 1)}}
    INC LR6 1 ; SET LR15 LR9 ;; INC LR15 1 ;;
    BLT.S LR15 LR10 out_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ;;
    SET LR9 CR0 ; MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;; DEC LR9 1 ;;
out_not_full:
    BLT.S LR6 LR13 out_pixel ;;
    INC LR4 1 ; INC LR7 1 ;; {{adjust('LR5', 2 * ob)}}
    SET LR15 CR0 ;; INC LR15 9 ;; BLT.S LR7 LR15 out_slot ;;
out_group_end:
    BLT.S LR9 CR0 out_pad ;;
    BGE.S LR4 LR12 out_last_partial ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.last_weight}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ; B out_pad ;;
out_last_partial:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ;;
out_pad:
    SET LR15 CR0 ;; {{adjust('LR15', (9 * out0_d3 + 127) // 128)}}
    BGE.S LR8 LR15 out_group_done ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
out_pad_loop:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.gather_limits}}.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ;; BLT.S LR8 LR15 out_pad_loop ;;
out_group_done:
    BLT.S LR4 LR12 out_group ;;
    INC LR3 1 ; INC LR14 1 ;; BLT.S LR3 LR10 out_channel_next ;;
    SET LR3 CR0 ; {{adjust('LR2', 2)}}
out_channel_next:
    BLT.S LR14 LR11 out_channel ;;
    HALT ;;
output_copy:
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR5 1 ;;
    {{adjust('LR6', out0_d3)}}
    {{adjust('LR7', out0_d2)}}
copy_new_x:
    SET LR4 CR0 ; SET LR1 LR5 ;;
copy_new_y:
    SET LR8 CR0 ;;
copy_new_block:
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.output_dims}}.H ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ;;
    {% if ob > 1 %}
    SET LR9 CR0 ; {{adjust('LR9', ob)}}
    BLT.S LR8 LR9 copy_new_block ;;
    {% endif %}
    {{adjust('LR1', (out0_d3 - 1) * ob)}}
    INC LR4 1 ;;
    BLT.S LR4 LR7 copy_new_y ;;
    {{adjust('LR5', ob)}}
    INC LR3 1 ;;
    BLT.S LR3 LR6 copy_new_x ;;
    HALT ;;
    {% if false %}
    {% if out0_d3 % 4 %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    {% for i in range(((-out0_d3) % 4) * ob) %}
    ACTIVATE.QUANTIZE {{act_out0}} CR0.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% endif %}
    {% endif %}
    INC LR14 {{stride}} ;;
    {% for i in range(stride) %}ADD LR3 LR3 {{cr.pitch}}.H ;;{% endfor %}
    BLT.S LR14 {{cr.ends}}.H row ;;
    {% if false %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR15 CR0 ;;
    {{adjust('LR11', out0_d2)}}
    {{adjust('LR12', out0_d3)}}
    {{adjust('LR15', cout)}}
height_channel:
    SET LR4 CR0 ; SET LR5 LR2 ;;
height_x:
    SET LR8 LR5 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
height_y:
    SET LR0 CR0 ; LD.MULT R0 LR8 {{cr.tmp}} ;;
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ; INC LR7 1 ;;
    {{adjust('LR8', out0_d3 * ob)}}
    {% if out0_d2 > 128 %}
    ADD LR0 LR9 CR1 ;;
    BLT.S LR0 LR10 height_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
height_not_full:
    {% endif %}
    BLT.S LR7 LR11 height_y ;;
    BLT.S LR9 CR0 height_stored ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.last_weight}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
height_stored:
    INC LR5 {{ob}} ; INC LR4 1 ;;
    BLT.S LR4 LR12 height_x ;;
    INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 LR10 height_channel_next ;;
    SET LR6 CR0 ; INC LR2 1 ;;
height_channel_next:
    BLT.S LR3 LR15 height_channel ;;
    HALT ;;
    {% elif true %}
new_start:
    SET LR1 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR1 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {{adjust('LR6', out0_d2)}}
    {{adjust('LR7', out0_d3)}}
row_y:
    SET LR2 LR8 ; SET LR5 CR0 ;;
col_x:
{% for b in range(ob) %}
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.output_dims}}.H ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endfor %}
    {{adjust('LR2', (out0_d2 - 1) * 2 * ob)}}
    INC LR5 1 ;;
    BLT.S LR5 LR7 col_x ;;
    {{adjust('LR8', 2 * ob)}}
    INC LR9 1 ;;
    BLT.S LR9 LR6 row_y ;;
    HALT ;;
width_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; SET LR4 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    {{adjust('LR11', cout)}}
    {{adjust('LR12', out0_d2)}}
    {{adjust('LR14', (6 * out0_d2 + 127) // 128)}}
    {{adjust('LR15', out0_d3)}}
width_x:
    SET LR3 CR0 ; SET LR6 CR0 ;;
width_group:
    SET LR5 CR0 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
width_row:
    SET LR7 CR0 ; SET LR8 LR2 ;;
width_pixel:
    SET LR0 CR0 ; LD.MULT R0 LR8 {{cr.tmp}} ;;
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ; INC LR7 1 ;;
    {% if true %}
    {% for digit in range(1) %}
    INC LR8 1 ; LD.MULT R0 LR8 {{cr.tmp}} ;;
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{cr.output_dims}}.H ; AGG.SUM LR9 {{cr.last_ic}}.H ;;
    {% endfor %}
    {{adjust('LR8', ob * nd - 1)}}
    SET LR0 LR9 ;;
    {% else %}
    {{adjust('LR8', ob)}}
    SET LR0 LR9 ;;
    {% endif %}
    INC LR0 1 ;;
    BLT.S LR0 LR10 width_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR13 1 ;;
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
width_not_full:
    BLT.S LR7 LR12 width_pixel ;;
    INC LR3 1 ; INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR6 LR10 width_channel_ready ;;
    SET LR6 CR0 ; INC LR2 {{nd}} ;;
width_channel_ready:
    BGE.S LR3 LR11 width_end_group ;;
    SET LR0 CR0 ;;
    {{adjust('LR0', 6)}}
    BLT.S LR5 LR0 width_row ;;
width_end_group:
    BLT.S LR9 CR0 width_pad ;;
    BGE.S LR3 LR11 width_final_tail ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.last_weight}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR13 1 ; B width_pad ;;
width_final_tail:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.gather_limits}}.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR13 1 ;;
width_pad:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
width_pad_loop:
    BGE.S LR13 LR14 width_group_done ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR13 1 ; B width_pad_loop ;;
width_group_done:
    BLT.S LR3 LR11 width_group ;;
    {{adjust('LR2', out0_d2 * ob * nd - (cout // 128) * nd)}}
    INC LR4 1 ;;
    BLT.S LR4 LR15 width_x ;;
    HALT ;;
    {% elif cout % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; DEC LR1 1 ;;
    {{adjust('LR5', out0_d2)}}
    {{adjust('LR6', out0_d3)}}
copy_x:
    SET LR3 CR0 ; SET LR2 LR4 ;;
copy_y:
    {% for i in range(ob) %}
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {{adjust('LR2', (out0_d3 - 1) * ob)}}
    INC LR3 1 ;;
    BLT.S LR3 LR5 copy_y ;;
    {% for i in range(((-out0_d2) % 8) * ob) %}
    ACTIVATE.QUANTIZE {{act_out0}} CR0.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {{adjust('LR4', ob)}}
    INC LR7 1 ;;
    BLT.S LR7 LR6 copy_x ;;
    HALT ;;
    {% elif cout == 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    DEC LR1 1 ; INC LR4 2 ;;
    {{adjust('LR6', out0_d2)}}
    {{adjust('LR7', out0_d3)}}
packed_x:
    SET LR5 CR0 ; SET LR0 LR2 ;;
packed_y:
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR3 ;;
    BNE LR9 CR0 packed_second ;;
    MULT.RC.VE LR3 CR1 0 LR3 {{ds}} {{cr.gather_limits}}.H ; ACC.STRIDE 64 off on LR3 ; INC LR9 1 ; B packed_advance ;;
packed_second:
    MULT.RC.VE LR3 CR1 0 LR3 {{ds}} {{cr.gather_limits}}.H ; ACC.STRIDE 64 off on LR4 ; SET LR9 CR0 ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
packed_advance:
    {{adjust('LR0', out0_d3)}}
    INC LR5 1 ;;
    BLT.S LR5 LR6 packed_y ;;
    BEQ LR9 CR0 packed_next ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; SET LR9 CR0 ;;
packed_next:
    {% for i in range(((-out0_d2) % 8) // 2) %}
    ACTIVATE.QUANTIZE {{act_out0}} CR0.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endfor %}
    INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR8 LR7 packed_x ;;
    HALT ;;
    {% elif true %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; DEC LR9 1 ; INC LR10 128 ;;
    {{adjust('LR11', out0_d2)}}
    SET LR14 CR0 ;;
    SET LR12 CR0 ;;
    {{adjust('LR12', out0_d2)}}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
transpose_x:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
transpose_group:
    SET LR7 CR0 ;;
transpose_slot:
    SET LR8 CR0 ; ADD LR0 LR2 LR5 ;;
transpose_y:
    {% if cout % 32 == 0 %}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.EE LR6 CR1 0 LR14 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ; INC LR0 {{ob}} ; INC LR8 1 ;;
    {% else %}
    BGE.S LR4 {{cr.gather_limits}}.L transpose_zero ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.EE LR6 CR1 0 LR14 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ; B transpose_advance ;;
transpose_zero:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ;;
transpose_advance:
    INC LR0 {{ob}} ; INC LR8 1 ;;
    {% endif %}
    ADD LR13 LR9 CR1 ;;
    BLT.S LR13 LR10 transpose_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    SET LR9 CR0 ; MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
    DEC LR9 1 ;;
transpose_not_full:
    BLT.S LR8 {{cr.output_dims}}.H transpose_y ;;
    INC LR4 1 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 LR10 transpose_channel_ok ;;
    SET LR6 CR0 ; INC LR5 1 ;;
transpose_channel_ok:
    BLT.S LR7 LR11 transpose_slot ;;
    BLT.S LR9 CR0 transpose_group_done ;;
    BLT.S LR4 {{cr.gather_limits}}.L transpose_regular_store ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; B transpose_stored ;;
transpose_regular_store:
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
transpose_stored:
    SET LR9 CR0 ; MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
    DEC LR9 1 ;;
transpose_group_done:
    BLT.S LR4 {{cr.gather_limits}}.L transpose_group ;;
    {{adjust('LR2', out0_d3 * ob)}}
    INC LR3 1 ;;
    BLT.S LR3 LR12 transpose_x ;;
    HALT ;;
    {% elif cout == 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR0 1 ; DEC LR1 1 ; INC LR4 2 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {{adjust('LR6', (out0_d3 + 1) // 2)}}
    {{adjust('LR7', out0_d2)}}
pack_row:
    SET LR8 CR0 ;;
pack_pair:
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR2 ; INC LR0 1 ;;
    MULT.RC.VE LR2 CR1 0 LR2 {{ds}} {{cr.gather_limits}}.H ; ACC.STRIDE 64 off on LR3 ;;
    {% if out0_d3 % 2 %}
    SET LR9 LR8 ;;
    INC LR9 1 ;;
    BGE.S LR9 LR6 pack_odd ;;
    {% endif %}
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR2 ; INC LR0 1 ;;
    MULT.RC.VE LR2 CR1 0 LR2 {{ds}} {{cr.gather_limits}}.H ; ACC.STRIDE 64 off on LR4 ;;
    {% if out0_d3 % 2 %}
    B pack_store ;;
pack_odd:
    MULT.EE LR2 CR0 0 LR2 {{ds}} {{cr.gather_limits}}.H ; ACC.STRIDE 64 off on LR4 ;;
pack_store:
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ;;
    BLT.S LR8 LR6 pack_pair ;;
    {% if out0_d3 % 4 == 1 %}
    MULT.EE LR2 CR0 0 LR2 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0}} CR0.L {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
    INC LR5 1 ;;
    BLT.S LR5 LR7 pack_row ;;
    HALT ;;
    {% else %}
    {# Pack four adjacent pixels, preserving the channel-major lane order. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; DEC LR1 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
    {{adjust('LR10', out0_d3)}}
    {{adjust('LR11', out0_d2)}}
    {{adjust('LR13', cout)}}
    INC LR14 128 ; INC LR15 4 ;;
generic_row:
    SET LR5 CR0 ;;
generic_group:
    SET LR8 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
generic_slot:
    SET LR2 CR0 ; SET LR7 CR0 ;;
generic_channel:
    BGE.S LR5 LR10 generic_zero ;;
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR3 {{cr.last_ic}}.H ; INC LR3 1 ;;
    B generic_advance ;;
generic_zero:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR3 {{cr.last_ic}}.H ; INC LR3 1 ;;
generic_advance:
    INC LR2 1 ; INC LR7 1 ;;
    BLT.S LR2 LR14 generic_not_block ;;
    SET LR2 CR0 ; BGE.S LR5 LR10 generic_not_block ;;
    INC LR6 1 ;;
generic_not_block:
    SET LR9 LR3 ;;
    INC LR9 1 ;;
    BLT.S LR9 LR14 generic_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
generic_not_full:
    BLT.S LR7 LR13 generic_channel ;;
    {% if cout % 128 %}
    BGE.S LR5 LR10 generic_no_tail ;;
    INC LR6 1 ;;
generic_no_tail:
    {% endif %}
    INC LR5 1 ; INC LR8 1 ;;
    BLT.S LR8 LR15 generic_slot ;;
    {% if (4 * cout) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.last_weight}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
    BLT.S LR5 LR10 generic_group ;;
    INC LR4 1 ;;
    BLT.S LR4 LR11 generic_row ;;
    HALT ;;
    {% if false %}
    {# Reorder the channel-lane intermediate into channel planes. #}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
    SET LR15 CR0 ;;
    {{adjust('LR15', out0_d3)}}
gather_channel:
    SET LR4 CR0 ; SET LR6 LR3 ;;
gather_pair:
    SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ;;
gather_row:
    SET LR7 CR0 ;;
gather_pixel:
    BGE.S LR4 {{cr.ends}}.H gather_zero ;;
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ;;
    B gather_after ;;
gather_zero:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; AGG.SUM.FIRST LR9 {{cr.last_ic}}.H ; INC LR9 1 ;;
gather_after:
    INC LR6 {{ob}} ; INC LR7 1 ;;
    SET LR11 LR9 ;;
    DEC LR11 127 ;;
    BLT.S LR11 CR0 gather_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{cr.gather_limits}}.H ; ACC.ADD.FIRST ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
gather_not_full:
    BLT.S LR7 LR15 gather_pixel ;;
    INC LR4 {{stride}} ; INC LR8 1 ;;
    SET LR11 CR0 ;;
    INC LR11 2 ;;
    BLT.S LR8 LR11 gather_row ;;
    BLT.S LR9 CR0 gather_pair_done ;;
    {% if out0_d2 % 2 and out0_d3 <= 128 %}
    BGT.S LR4 {{cr.ends}}.H gather_last_odd ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% if out0_d2 % 2 and out0_d3 <= 128 %}
    B gather_pair_done ;;
gather_last_odd:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.last_weight}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
gather_pair_done:
    BLT.S LR4 {{cr.ends}}.H gather_pair ;;
    INC LR2 1 ; INC LR10 1 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR2 LR11 gather_next_channel ;;
    SET LR2 CR0 ; INC LR3 1 ;;
gather_next_channel:
    BLT.S LR10 {{cr.gather_limits}}.L gather_channel ;;
    HALT ;;
    {% endif %}
    {% endif %}
