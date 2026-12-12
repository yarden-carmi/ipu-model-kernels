{# Channel-row dot products collect directly into the packed output row. #}
{% set rank4 = h > 1 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set ib = (cin + 127) // 128 %}
{% set samples = 16 %}
{% set paired = not rank4 and out0_d2 >= 2 %}
{% set all_pairs = paired and padding == 0 and out0_d2 % 2 == 0 %}
{% set ow = out0_d3 if rank4 else out0_d2 %}
{% set pitch = cr.pitch_pair ~ '.L' %}

{% macro dot(n) %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    {% for c in range(n) %}
    LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR11 1 ; INC LR10 1
    {% if not loop.last %}; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro paired_dot(n, finish='') %}
    # Both pixels consume each weight before it is replaced. After the
    # prologue, every operand load is issued alongside a multiply.
    ADD LR8 LR7 {{cr.steps}} ; SET LR9 LR6 ; SET LR11 LR2 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
    INC LR9 1 ; SET LR10 LR7 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for c in range(n) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR9 {{ds}} ; INC LR8 1 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}}{% if not loop.last %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0{% endif %} ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR9 {{ds}}{% if not loop.last %} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% else %}{{finish}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro store(lanes) %}
    SET LR10 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    {% if act_out0 == 'gelu' %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{lanes}} {{oq}} {{cr.out0}} LR1 ;;
    {% else %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;
    {% for i in range(samples) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{lanes}} {{oq}} {{cr.samples}} LR10
    {% if i %}; INC LR10 1{% endif %}
    {% if loop.first or loop.last %}; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ;;
    {% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    {% if not loop.last %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0
    {% else %}; ACTIVATE.QUANTIZE identity {{lanes}} {{oq}} {{cr.out0}} LR1{% endif %} ;;
    {% endfor %}
    {% endif %}
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
{% if not rank4 and kh == 1 and cout % 128 == 0 and act_out0 == 'gelu' %}
    # The output row is a tile of 128 channels at one pixel. Walk input
    # rows outside the channel loop so each serves the entire tile.
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    INC LR15 126 ;;
    {% if padding %}DEC LR5 {{padding * ib}} ;;{% endif %}
tile_pixel:
    SET LR2 CR0 ;;
    INC LR2 4 ;;
tile_output:
    SET LR8 LR3 ; SET LR10 LR5 ; SET LR9 LR3 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR2 1 ;
    {{'INC' if kw >= padding else 'DEC'}} LR9 {{(kw - padding)|abs}} {% if padding %}; DEC LR8 {{padding}}{% endif %} ;;
tile_tap:
    {% if padding %}
    BLT.S LR8 CR0 tile_skip ;;
    BGE.S LR8 {{cr.idims}}.L tile_skip ;;
    {% endif %}
    SET LR7 LR10 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    INC LR7 {{ib}} ;;
tile_input:
    SET LR6 CR0 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    DEC LR6 1 ;;
tile_channel:
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR6 1 ;
    LD.MULT R0 LR2 {{cr.weights}} ; INC LR2 1 ; BLT.S LR6 LR15 tile_channel ;;
    # Skip the unused half of the weight pitch and prime the next dot.
    INC LR10 1 ; INC LR2 128 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    BLT.S LR10 LR7 tile_input ;;
    INC LR8 1 ;;
    BLT.S LR8 LR9 tile_tap ;;
    B tile_store ;;
    {% if padding %}
tile_skip:
    ADD LR2 LR2 LR12 ; INC LR10 {{ib}} ; INC LR8 1 ;;
    BLT.S LR8 LR9 tile_tap ;;
    {% endif %}
tile_store:
    LD.MULT R0 LR0 {{cr.weights}} ; INC LR2 127 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; BLT.S LR2 {{cr.weight_end}} tile_output ;;
    INC LR3 {{stride}} ; INC LR5 {{stride * ib}} ;;
    BLT.S LR3 {{cr.limits}}.L tile_pixel ;;
{% elif not rank4 and out0_d1 == 1 %}
    INC LR2 4 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
channel:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    {% if all_pairs %}INC LR4 14 ;;{% endif %}
    {% if padding %}SUB LR7 LR7 LR14 ;;{% endif %}
row:
    SET LR6 CR0 ; LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
pixel:
    {% if all_pairs %}
    {{paired_dot(kw * ib, ' ; INC LR6 2 ; INC LR5 ' ~ (2 * stride) ~ ' ; INC LR7 ' ~ (2 * stride * ib) ~ ' ; BLT.S LR6 LR4 pair_continue')}}
    BGE.S LR5 {{cr.limits}}.L activate_tail ;;
    {{store(cr.pitch_pair ~ '.H')}}
    B row ;;
pair_continue:
    BLT.S LR5 {{cr.limits}}.L pixel ;;
activate_tail:
    {{store(cr.ds_pair ~ '.H')}}
    {% else %}
    {% if paired %}
    # Pair interior pixels only when both fit in this accumulator row.
    SET LR8 LR5 ; SET LR9 LR6 ;;
    {% set reach = stride + kw - 1 - padding %}
    {{'INC' if reach >= 0 else 'DEC'}} LR8 {{reach | abs}} ; INC LR9 1 ;;
    BGE.S LR9 {{cr.one_lane}}.H single_pixel ;;
    BGE.S LR8 {{cr.idims}}.L single_pixel ;;
    {% if padding %}
    SET LR8 LR5 ;;
    DEC LR8 {{padding}} ;;
    BLT.S LR8 CR0 single_pixel ;;
    {% endif %}
    {{paired_dot(kw * ib)}}
    INC LR6 2 ; INC LR5 {{2*stride}} ; INC LR7 {{2*stride*ib}} ; B pixel_done ;;
single_pixel:
    {% endif %}
    SET LR11 LR2 ;;
    {% if not rank4 and not padding %}
    INC LR11 1 ; SET LR10 LR7 ;;
    {{dot(kw * ib)}}
    {% else %}
    SET LR8 LR5 ; SET LR9 LR7 ; INC LR11 1 ;;
    {% if padding %}DEC LR8 {{padding}} ;;{% endif %}
    {% for y in range(kw) %}
    {% if padding %}
    BLT.S LR8 CR0 skip_y{{y}} ;;
    BGE.S LR8 {{cr.idims}}.L skip_y{{y}} ;;
    {% endif %}
    SET LR10 LR9 ;;
    {{dot(ib)}}
    {% if padding %}
    B next_y{{y}} ;;
skip_y{{y}}:
    INC LR11 {{2*ib}} ;;
next_y{{y}}:
    {% endif %}
    {% if not loop.last %}ADD LR9 LR9 {{pitch}} ; INC LR8 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
    INC LR6 1 ; INC LR5 {{stride}} ; ADD LR7 LR7 {{cr.steps}} ;;
    {% if paired %}pixel_done:{% endif %}
    BGE.S LR5 {{cr.limits}}.L activate_tail ;;
    BLT.S LR6 {{cr.one_lane}}.H pixel ;;
    {{store(cr.pitch_pair ~ '.H')}}
    B row ;;
activate_tail:
    {{store(cr.ds_pair ~ '.H')}}
    {% endif %}
    INC LR2 {{1 + 2 * kh * kw * ib}} ;;
    BLT.S LR2 {{cr.weight_end}} channel ;;
{% else %}
    SET LR4 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    {% if rank4 and padding %}DEC LR13 {{padding * in0_d3 * ib}} ;;{% endif %}
output_y:
    SET LR3 CR0 ; SET LR5 LR13 ;;
    {% if padding %}DEC LR5 {{padding * ib}} ;;{% endif %}
group:
    SET LR14 CR0 ; SET LR6 CR0 ;;
    INC LR14 16 ;;
packed_pixel:
    SET LR2 CR0 ;;
    INC LR2 4 ;;
packed_channel:
    LD.MULT R0 LR2 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM.FIRST LR6 {{cr.one_lane}}.L ; INC LR2 1 ;;
    SET LR11 LR4 ; SET LR9 LR5 ; SET LR12 CR0 ;;
    {% if rank4 and padding %}DEC LR11 {{padding}} ;;{% endif %}
    INC LR12 {{kh if rank4 else 1}} ;;
packed_tap_y:
    {% if rank4 and padding %}
    BLT.S LR11 CR0 packed_skip_y ;;
    BGE.S LR11 {{cr.idims}}.L packed_skip_y ;;
    {% endif %}
    SET LR8 LR3 ; SET LR7 LR9 ;;
    {% if padding %}DEC LR8 {{padding}} ;;{% endif %}
    {% for x in range(kw) %}
    {% if padding %}
    BLT.S LR8 CR0 packed_skip_x{{x}} ;;
    BGE.S LR8 {{cr.idims}}.{{'H' if rank4 else 'L'}} packed_skip_x{{x}} ;;
    {% endif %}
    {# The shared dot macro advances its weight pointer in LR11. #}
    SET LR10 LR7 ; SET LR11 LR2 ;;
    {{dot(ib)}}
    SET LR2 LR11 ;;
    {% if padding %}
    B packed_next_x{{x}} ;;
packed_skip_x{{x}}:
    INC LR2 {{2 * ib}} ;;
packed_next_x{{x}}:
    {% endif %}
    {% if not loop.last %}INC LR7 {{ib}} ; INC LR8 1 ;;{% endif %}
    {% endfor %}
    {% if rank4 and padding %}
    B packed_next_y ;;
packed_skip_y:
    INC LR2 {{2 * ib * kw}} ;;
packed_next_y:
    {% endif %}
    {% if rank4 %}
    ADD LR9 LR9 {{pitch}} ; DEC LR12 1 ;;
    SET LR11 LR4 ; {{'INC' if kh >= padding else 'DEC'}} LR11 {{(kh - padding) | abs}} ; SUB LR11 LR11 LR12 ;;
    BLT.S CR0 LR12 packed_tap_y ;;
    {% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR15 packed_row_open ;;
    {{store(ds)}}
    SET LR6 CR0 ;;
packed_row_open:
    BLT.S LR2 {{cr.weight_end}} packed_channel ;;
    INC LR3 {{stride}} ; INC LR5 {{stride * ib}} ; DEC LR14 1 ;;
    BGE.S LR3 {{cr.limits}}.{{'H' if rank4 else 'L'}} packed_final_group ;;
    BLT.S CR0 LR14 packed_pixel ;;
    {% if 16 * cout % 128 %}{{store(cr.pitch_pair ~ '.H')}}{% endif %}
    B group ;;
packed_final_group:
    {% set last_pixels = (ow - 1) % 16 + 1 %}
    {% if last_pixels * cout % 128 %}{{store(cr.ds_pair ~ '.H')}}{% endif %}
    {% if rank4 %}
    {% set gap = (16 * cout + 127) // 128 - (last_pixels * cout + 127) // 128 %}
    INC LR4 {{stride}} ; INC LR13 {{stride * in0_d3 * ib}} {% if gap %}; INC LR1 {{gap}}{% endif %} ;;
    BLT.S LR4 {{cr.limits}}.L output_y ;;
    {% endif %}
{% endif %}
    HALT ;;
