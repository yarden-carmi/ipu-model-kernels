{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{% set interleaved = h > 32 and (cout <= 8 or cin == 64) %}
{# v13 packs the stage loop bound into a signed half for the native-pair path. #}
{% set native_pairs = interleaved and cin == 64 and cout == 64 and in0_d2 * in0_d3 <= 32767 %}
{% set v12 = cr.v12 ~ ('.L' if native_pairs and stride == 1 and groups == 1 and kh == 3 and kw == 3 and padding == 1 else '') %}
{% set precise = h > 32 and cin <= 64 and not interleaved %}
{% set compact = cin == 128 and cout % 128 == 0 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% set tiled = cin >= 256 and cin % 128 == 0 and cout % 128 == 0 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and in0_d2 <= 32 and in0_d3 <= 32 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% if tiled %}
{# F(4x4,3x3), with F(2,3) on either two-output edge. #}
{% set bx = [[(0,4),(2,-5),(4,1)],[(1,-4),(2,-4),(3,1),(4,1)],[(1,4),(2,-4),(3,-1),(4,1)],[(1,-2),(2,-1),(3,2),(4,1)],[(1,2),(2,-1),(3,-2),(4,1)],[(1,4),(3,-5),(5,1)]] %}
{% set ax = [[(0,6),(1,-4),(2,-4),(3,1),(4,1)],[(1,-4),(2,4),(3,2),(4,-2)],[(1,-4),(2,-4),(3,4),(4,4)],[(1,-4),(2,4),(3,8),(4,-8),(5,24)]] %}
{% set padded_width = in0_d3 + 2 + in0_d3 % 4 %}
{% set tiles = ((in0_d3+3)//4)*((in0_d2+3)//4) %}
{% macro padded_base(ptr) %}
    SET {{ ptr }} {{ cr.offsets }}.L ;;
    ADD {{ ptr }} {{ ptr }} {{ cr.offsets }}.H ;;
    {{ offset(ptr, 72*ib) }}
{% endmacro %}
{% set vec = 'MULT.VE LR0 CR1 0 LR0 ' ~ full ~ ' ' ~ qi %}
{% set zero = 'MULT.VE LR0 CR0 0 LR0 ' ~ full ~ ' ' ~ qi %}
{% macro split(ptr, stored=false, advance=1) %}
    {% if not stored %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} {{ ptr }} ;;
    {% endif %}
    LD.MULT R0 {{ ptr }} {{ cr.staged }} ;;
    INC {{ ptr }} 1 ; {{ vec }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} {{ ptr }} ;;
    INC {{ ptr }} {{ advance }} ;;
{% endmacro %}
{% macro linear(terms, distance, digits, first=true, s24='LR2', dst='') %}
    {% set sequence = [] %}
    {% for i, scale in terms %}{% for d in range(digits) %}{% set unused = sequence.append((i*distance+d, scale)) %}{% endfor %}{% endfor %}
    SET LR8 LR5 {% if not sequence[0][0] %}; LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0{% endif %} ;;
    {% if sequence[0][0] %}INC LR8 {{ sequence[0][0] }} ; LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0 ;;{% endif %}
    {% for pos, scale in sequence %}
    {% set magnitude = scale | abs %}
    {% set scalar = {1:'CR1', 2:'LR10', 4:'LR12', 5:'LR14', 8:'LR15', 6:'LR9', 24:s24}[magnitude] %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ 'ADD' if scale > 0 else 'SUB' }}{{ '.FIRST' if first and loop.first else '' }}{% if not loop.last %} ; INC LR8 {{ sequence[loop.index][0]-pos }} ; LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0{% elif dst %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} {{ dst }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro transform_scalars() %}
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR12 128 ; INC LR14 128 ; INC LR15 128 ;;
    INC LR12 2 ; INC LR14 3 ; INC LR15 4 ;;
{% endmacro %}
{% macro input_transform(distance, digits, gap, coord, limit, tail, tag) %}
    {# On the edge the last three inputs are zero. Rescale the shared
       forms for points 0 and +/-1; keep 4*d1 at infinity. #}
    {% if tail %}
    BLT.S {{ coord }} {{ limit }} {{tag}}_input_0 ;;
    DEC LR14 1 ;;
{{tag}}_input_0:
    {% endif %}
    {% for row in bx %}
    {% if tail and loop.index0 == 1 %}
    BLT.S {{ coord }} {{ limit }} {{tag}}_input_1 ;;
    INC LR14 1 ; INC LR12 8 ;;
{{tag}}_input_1:
    {% elif tail and loop.index0 == 3 %}
    BLT.S {{ coord }} {{ limit }} {{tag}}_input_3 ;;
    DEC LR12 8 ; INC LR6 {{4+2*gap}} ; B {{tag}}_input_5 ;;
{{tag}}_input_3:
    {% elif tail and loop.index0 == 5 %}
{{tag}}_input_5:
    {% endif %}
    {{ linear(row, distance, digits, dst='LR6') }}
    {{ split('LR6', true, 1 + (gap if not loop.last else 0)) }}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
    {{ padded_base('LR4') }}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
pad_y:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
pad_x:
    BLT.S LR1 CR0 pad_zero ;;
    BGE.S LR1 {{ cr.v9 }}.L pad_zero ;;
    BLT.S LR2 CR0 pad_zero ;;
    BGE.S LR2 {{ cr.v10 }}.L pad_zero ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ vec }} ; ACC.ADD.FIRST ; INC LR3 1 ; B pad_store ;;
pad_zero:
    {{ zero }} ; ACC.ADD.FIRST ;;
pad_store:
    SET LR5 CR0 ;;
pad_block:
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR4 ;;
    INC LR4 1 ; INC LR5 1 ; BEQ LR5 {{ cr.v13 }}.L pad_advance ;;
    BLT.S LR1 CR0 pad_block ;;
    BGE.S LR1 {{ cr.v9 }}.L pad_block ;;
    BLT.S LR2 CR0 pad_block ;;
    BGE.S LR2 {{ cr.v10 }}.L pad_block ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ vec }} ; ACC.ADD.FIRST ; INC LR3 1 ; B pad_block ;;
pad_advance:
    SET LR9 {{ cr.v10 }}.L ;;
    {% if in0_d3 % 4 %}INC LR9 {{ in0_d3 % 4 }} ;;{% endif %}
    INC LR2 1 ; BLT.S LR2 LR9 pad_x ;;
    SET LR9 {{ cr.v9 }}.L ;;
    {% if in0_d2 % 4 %}INC LR9 {{ in0_d2 % 4 }} ;;{% endif %}
    INC LR1 1 ; BLT.S LR1 LR9 pad_y ;;

    SET LR11 CR0 ; LD.MULT R1 LR0 {{ cr.weights }} ;;
    SET LR1 CR0 ; SET LR2 CR0 ;;
    {{ padded_base('LR3') }}
tile:
    {{ transform_scalars() }}
    SET LR5 LR3 ; SET LR6 {{ cr.offsets }}.L ; SET LR9 CR0 ;;
    ADD LR6 LR6 {{ cr.offsets }}.H ;;
    SET LR7 CR0 ;;
    INC LR7 5 ;;
horizontal_in_y:
    SET LR4 CR0 ;;
horizontal_in_block:
    SET LR10 CR0 ;;
    INC LR10 129 ;;
    {{ input_transform(ib, 1, 0, 'LR1', cr.v10 ~ '.H', in0_d3 % 4, 'horizontal') }}
    INC LR5 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.v13 }}.L horizontal_in_block ;;
    {{ offset('LR5', (padded_width-1)*ib) }}
    INC LR9 1 ; BLT.S LR9 LR7 horizontal_in_y ;;

    SET LR6 LR11 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    INC LR7 5 ;;
vertical_in_x:
    SET LR4 CR0 ; ADD LR5 LR9 LR9 ;;
    ADD LR5 LR5 {{ cr.offsets }}.L ;;
    ADD LR5 LR5 {{ cr.offsets }}.H ;;
vertical_in_block:
    SET LR10 CR0 ;;
    INC LR10 129 ;;
    {{ input_transform(12*ib, 2, 2*(ib-1), 'LR2', cr.v9 ~ '.H', in0_d2 % 4, 'vertical') }}
    INC LR5 12 ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.v13 }}.L vertical_in_next_block ;;
    {% if in0_d3 % 4 %}
    INC LR9 1 ; BGE.S LR9 LR7 advance_input_tile ;;
    BLT.S LR1 {{ cr.v10 }}.H vertical_in_x ;;
    SET LR10 CR0 ;;
    INC LR10 3 ;;
    BNE LR9 LR10 vertical_in_x ;;
    INC LR9 2 ; INC LR6 {{24*ib}} ; B vertical_in_x ;;
    {% else %}INC LR9 1 ; BLT.S LR9 LR7 vertical_in_x ;;
    {% endif %}
    B advance_input_tile ;;
vertical_in_next_block:
    DEC LR6 {{ 10*ib }} ; B vertical_in_block ;;
advance_input_tile:
    SET LR11 LR6 ; INC LR3 {{4*ib}} ; INC LR1 4 ; BLT.S LR1 {{ cr.v10 }}.H tile ;;
    {{ offset('LR3', (3*padded_width+2)*ib) }}
    SET LR1 CR0 ; INC LR2 4 ; BLT.S LR2 {{ cr.v9 }}.H tile ;;
    SET LR11 CR0 ; SET LR13 CR1 ;;
{% macro coeff(a,b,c) %}
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR12 {{128+a}} ; INC LR14 {{128+b}} ; INC LR15 {{128+c}} ; B generate ;;
{% endmacro %}
{% macro choose(index, tag) %}
    BNE {{index}} LR10 {{tag}}_not_alt ;;
    {{ coeff(1,8,1) }}
{{tag}}_not_alt:
    INC LR10 1 ;;
    BNE {{index}} LR10 {{tag}}_minus2 ;;
    {{ coeff(8,1,1) }}
{{tag}}_minus2:
    {{ coeff(10,9,6) }}
{% endmacro %}
output_block:
    SET LR1 CR0 ;;
mix_y:
    ADD LR5 LR13 {{ cr.weights }} ; SET LR10 CR0 ;;
    INC LR10 2 ;;
    BLT.S LR1 LR10 mix_y_ready ;;
    INC LR10 3 ;;
    BEQ LR1 LR10 mix_y_infinity ;;
    ADD LR6 LR5 {{ cr.v12 }}.H ; SET LR4 CR0 ;;
    ADD LR9 LR6 {{ cr.v12 }}.H ; SET LR7 {{ cr.offsets }}.L ;;
    ADD LR7 LR7 {{ cr.offsets }}.H ;;
    SET LR8 {{ cr.v12 }}.H ; SET LR10 CR0 ;;
    INC LR10 2 ;;
    {{ choose('LR1', 'eval_y') }}
mix_y_infinity:
    ADD LR5 LR5 {{ cr.v12 }}.H ;;
    ADD LR5 LR5 {{ cr.v12 }}.H ; B mix_y_start ;;
mix_y_ready:
    BZ LR1 mix_y_start ;;
    ADD LR5 LR5 {{ cr.v12 }}.H ; B mix_y_start ;;
generated_y:
    SET LR5 {{ cr.offsets }}.L ;;
    ADD LR5 LR5 {{ cr.offsets }}.H ;;
    ADD LR5 LR5 {{ cr.staged }} ;;
mix_y_start:
    SET LR2 CR0 ; SET LR3 LR5 ;;
mix_x:
    SET LR7 LR3 ; BZ LR2 mix_coeff ;;
    ADD LR6 LR3 {{ cr.v12 }}.L ;;
    SET LR7 LR6 ; BEQ LR2 CR1 mix_coeff ;;
    ADD LR9 LR6 {{ cr.v12 }}.L ; SET LR10 CR0 ;;
    INC LR10 5 ; SET LR7 LR9 ;;
    BEQ LR2 LR10 mix_coeff ;;
    SET LR5 LR3 ; SET LR4 CR1 ; SET LR7 {{ cr.offsets }}.L ;;
    ADD LR7 LR7 {{ cr.offsets }}.H ; SET LR8 {{ cr.v12 }}.L ;;
    ADD LR7 LR7 {{ cr.v12 }}.H ;;
    SET LR10 CR0 ;;
    INC LR10 2 ;;
    {{ choose('LR2', 'eval_x') }}
generate:
    LD.MULT R1 LR0 {{ cr.weights }} ; DEC LR8 2 ; SET LR10 CR0 ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR5 CR0 LR0 ;;
gen_rows:
    {% for ptr, scalar, nextptr in [('LR5','LR12','LR6'),('LR6','LR14','LR9'),('LR9','LR15','')] %}
    INC {{ptr}} 1 ; LD.MULT.CYCLIC {{ptr}} CR0 LR0 ; MULT.RC.VE LR0 {{scalar}} 0 LR0 {{full}} {{qi}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if loop.first %} ; INC LR7 1{% endif %} ;;
    INC {{ptr}} 1 ; MULT.RC.VE LR0 {{scalar}} 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if nextptr %} ; LD.MULT.CYCLIC {{nextptr}} CR0 LR0{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7{% endif %} ;;
    {% endfor %}
    LD.MULT R0 LR7 {{ cr.staged }} ;;
    INC LR7 1 ; {{ vec }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR10 2 ; LD.MULT.CYCLIC LR5 CR0 LR0 ; BLT.S LR10 LR8 gen_rows ;;
    INC LR7 1 ;;
    BZ LR4 generated_y ;;
    SUB LR7 LR7 {{ cr.v12 }}.L ;;
    ADD LR7 LR7 {{ cr.staged }} ;;
mix_coeff:
    SET LR10 LR2 ; SET LR3 CR0 ;;
    {{ offset('LR3', tiles-1) }}
    {# Input transforms are tile-major, with x then y inside each tile. #}
    ADD LR9 LR1 LR1 ;;
    ADD LR10 LR10 LR10 ;;
    ADD LR10 LR10 LR10 ;;
    ADD LR9 LR9 LR10 ;;
    ADD LR10 LR10 LR10 ;;
    ADD LR9 LR9 LR10 ;;
    SET LR10 LR9 ; ADD LR4 LR9 {{ cr.offsets }}.L ;;
    {% for n in range(ib-1) %}ADD LR9 LR9 LR10 ;;{% endfor %}
    {% if in0_d3 % 4 %}
    SET LR10 CR0 ;;
    INC LR10 {{ (in0_d3+3)//4 - 1 }} ;;
    {% endif %}
mix_next_tile:
    {{ zero }} ; ACC.ADD.FIRST ;;
    {% if in0_d2 % 4 %}
    SET LR15 CR0 ;;
    INC LR15 3 ;;
    BLT.S LR1 LR15 mix_check_x ;;
    INC LR15 2 ;;
    BEQ LR1 LR15 mix_check_x ;;
    SET LR15 CR0 ;;
    {{ offset('LR15',(in0_d3+3)//4) }}
    BLT.S LR3 LR15 mix_skip ;;
mix_check_x:
    {% endif %}
    {% if in0_d3 % 4 %}BZ LR10 mix_right_edge ;;
mix_active_tile:
    DEC LR10 1 ;;
    {% endif %}
mix_each_tile:
    SET LR5 LR7 ; SET LR6 LR9 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR5 CR0 LR0 ; DEC LR6 1 ;;
mix_input_block:
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.staged }} ; SET LR8 CR0 ; SET LR15 CR0 ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.staged }} ; INC LR15 128 ;;
mix_input_lane:
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; SET LR14 LR15 ; INC LR15 1 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 CR0 LR0 ;;
    SET LR14 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 CR0 LR0 ; BLT.S LR8 {{ cr.v11 }}.L mix_input_lane ;;
    INC LR12 1 ; BLT.S LR12 {{ cr.v13 }}.L mix_input_block ;;
mix_store:
    {{ split('LR4', false, 71) }}
    {% if 72*ib > 255 %}{{ offset('LR9',72*ib) }}DEC LR3 1 ; BLT.S CR0 LR3 mix_next_tile ;;
    {% else %}INC LR9 {{72*ib}} ; DEC LR3 1 ; BLT.S CR0 LR3 mix_next_tile ;;
    {% endif %}
    SET LR15 CR0 ;;
    INC LR15 5 ;;
    INC LR2 1 ; BLT.S LR2 LR15 mix_x_restore ;;
    SET LR15 CR0 ;;
    INC LR15 5 ;;
    INC LR1 1 ; BLT.S LR1 LR15 mix_y ;;
    B inverse_start ;;
mix_x_restore:
    ADD LR3 LR13 {{ cr.weights }} ; SET LR10 CR0 ;;
    INC LR10 2 ;;
    BLT.S LR1 LR10 mix_basis_small ;;
    INC LR10 3 ;;
    BEQ LR1 LR10 mix_basis_inf ;;
    SET LR3 {{ cr.offsets }}.L ;;
    ADD LR3 LR3 {{ cr.offsets }}.H ;;
    ADD LR3 LR3 {{ cr.staged }} ; B mix_x ;;
mix_basis_inf:
    ADD LR3 LR3 {{ cr.v12 }}.H ;;
mix_basis_small:
    BZ LR1 mix_x ;;
    ADD LR3 LR3 {{ cr.v12 }}.H ; B mix_x ;;
    {% if in0_d3 % 4 %}
mix_right_edge:
    INC LR10 {{ (in0_d3+3)//4 }} ; SET LR15 CR0 ;;
    INC LR15 3 ;;
    BLT.S LR2 LR15 mix_active_tile ;;
    INC LR15 2 ;;
    BEQ LR2 LR15 mix_active_tile ;;
    DEC LR10 1 ; B mix_store ;;
    {% endif %}
    {% if in0_d2 % 4 %}
mix_skip:
    {% if in0_d3 % 4 %}
    BNZ LR10 mix_skip_advance ;;
    INC LR10 {{ (in0_d3+3)//4 }} ;;
mix_skip_advance:
    DEC LR10 1 ;;
    {% endif %}
    B mix_store ;;
    {% endif %}
inverse_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.offsets }}.L ;;
    ADD LR13 LR13 {{ cr.v11 }}.H ;;
    SET LR4 LR11 ; LD.MULT R1 LR0 {{ cr.weights }} ;;
inverse_tile:
    SET LR5 LR3 ; SET LR7 {{ cr.offsets }}.L ;;
    ADD LR7 LR7 {{ cr.offsets }}.H ;;
    {{ transform_scalars() }}
    SET LR10 CR0 ;;
    INC LR10 129 ;;
    SET LR9 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR9 134 ; INC LR6 135 ; INC LR14 5 ;;
    {% macro vertical_inverse(matrix) %}
    {% for row in matrix %}
    {% if loop.index0 == 1 and in0_d2 % 4 %}
    {{ linear(row, 2, 2, true, 'LR6') }}
    BLT.S LR2 {{ cr.v9 }}.H vertical_store_second ;;
    {{ linear([(5,-6)], 2, 2, false, 'LR6') }}
vertical_store_second:
    {{ split('LR7') }}
    BGE.S LR2 {{ cr.v9 }}.H vertical_tail_done ;;
    {% else %}{{ linear(row, 2, 2, true, 'LR6', 'LR7') }}{{ split('LR7', true) }}{% endif %}
    {% endfor %}
    {% endmacro %}
vertical_out:
    {{ vertical_inverse(ax) }}
    {% if in0_d2 % 4 %}
    B vertical_out_next ;;
vertical_tail_done:
    INC LR7 4 ;;
vertical_out_next:
    {% endif %}
    INC LR5 12 ; DEC LR14 1 ; BLT.S CR0 LR14 vertical_out ;;
    SET LR5 {{ cr.offsets }}.L ;;
    ADD LR5 LR5 {{ cr.offsets }}.H ;;
    SET LR7 LR13 ;;
    SET LR6 LR4 ;;
    SET LR9 CR0 ; SET LR14 LR2 ; SET LR2 CR0 ;;
    INC LR9 134 ; INC LR2 135 ; SET LR15 CR0 ;;
    INC LR15 132 ;;
{% macro output_columns(matrix) %}
{% for terms in matrix %}
    {% if loop.index0 == 2 and in0_d3 % 4 %}BGE.S LR1 {{ cr.v10 }}.H horizontal_out_tail ;;{% endif %}
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    {{ vec }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    {{ vec }} ; ACC.ADD ; DEC LR7 1 ;;
     {{ linear(terms, 8, 2, false) }}
    {% if loop.index0 == 1 and in0_d3 % 4 %}
    BLT.S LR1 {{ cr.v10 }}.H horizontal_store_second ;;
    {{ linear([(5,-6)], 8, 2, false) }}
horizontal_store_second:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 {{ ob }} ;;
{% endfor %}
{% endmacro %}
horizontal_out:
    {{ output_columns(ax) }}
    {{ offset('LR6', (in0_d3-4)*ob) }}
    {% if in0_d3 % 4 %}
    B horizontal_out_end ;;
horizontal_out_tail:
    {{ offset('LR6', (in0_d3-2)*ob) }}
    {% endif %}
horizontal_out_end:
    SET LR8 {{ cr.offsets }}.L ;;
    ADD LR8 LR8 {{ cr.offsets }}.H ;;
    INC LR8 6 ;;
    {% if in0_d2 % 4 %}
    BLT.S LR14 {{ cr.v9 }}.H horizontal_out_next ;;
    DEC LR8 4 ;;
horizontal_out_next:
    {% endif %}
    INC LR5 2 ; BLT.S LR5 LR8 horizontal_out ;;
advance_inverse_tile:
    SET LR2 LR14 ;;
    INC LR3 72 ; INC LR4 {{ 4*ob }} ; INC LR1 4 ; BLT.S LR1 {{ cr.v10 }}.H inverse_tile ;;
    {{ offset('LR4', (4*in0_d3-4*((in0_d3+3)//4))*ob) }}
    SET LR1 CR0 ; INC LR2 4 ; BLT.S LR2 {{ cr.v9 }}.H inverse_tile ;;
    ADD LR13 LR7 CR1 ;;
    INC LR13 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.v13 }}.H output_block ;;
    HALT ;;
{% elif cin <= 64 and cout <= 128 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% macro loadtap(tap, slot) %}
 {% set dy, dx = tap %}
 {{ ['SUB','SET','ADD'][dx+1] }} LR6 {{ ['LR4','LR3','LR5'][dy+1] }}{{ ' CR1' if dx else '' }} ; LD.MULT.CYCLIC LR6 {{ cr.staged if slot == 'LR0' else cr.in0 }} {{ slot }}
{% endmacro %}
{% macro pair(tag, taps, native=false) %}
 {{ loadtap(taps[0], 'LR0') }} ; SET LR8 LR15 ;;
 {% if taps|length == 2 %}{{ loadtap(taps[1], 'LR11') }}{% if native %} ; BNE {{ qi }} {{ cr.v12 }}.H dot_{{ tag }}{% endif %} ;;{% elif interleaved and cin == 64 %}{{ loadtap(taps[0], 'LR11') }} ;;{% endif %}
 {% if interleaved %}
 {% if native %}
 {# E1 uses native packed tap pairs; other formats keep both digits. #}
 ADD LR7 LR7 {{ cr.v13 }}.H ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 SET LR6 {{ v12 }} ;;
 DEC LR6 1 ;;
 native_{{ tag }}:
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 LR6 native_{{ tag }} ;;
 SUB LR7 LR7 {{ cr.v13 }}.H ; LD.MULT R0 LR7 {{ cr.weights }} ; B end_{{ tag }} ;;
 {% endif %}
 {% if cin == 64 and taps|length == 1 %}
 SET LR6 {{ v12 }} ;;
 DEC LR6 1 ;;
 dot_{{ tag }}:
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 LR6 dot_{{ tag }} ;;
 {% else %}
 {% if cout > 8 %}dot_{{ tag }}:{% endif %}
 {% for c in range(cout if cout <= 8 else 1) %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
  MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }}{% if cout > 8 %} ; BLT.S LR8 {{ v12 }} dot_{{ tag }}{% endif %} ;;
 {% endfor %}
 {% endif %}
 {% elif cout <= 32 %}
 {% for c in range(cout) %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% endfor %}
 {% else %}
 dot_{{ tag }}:
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.v12 }} dot_{{ tag }} ;;
 {% endif %}
 {% if native %}end_{{ tag }}:{% endif %}
{% endmacro %}
{% macro pixel(y, x) %}
 {% set tag = (y+1) ~ '_' ~ (x+1) %}
 {% set idx = (y+1)*3+x+1 %}
 {% set starts = ['CR0', 'LR9', 'LR10', 'LR13', 'LR14', cr.full ~ '.H', cr.tail ~ '.H', cr.offsets ~ '.L', cr.offsets ~ '.H'] %}
 {% set taps = [] %}
 {% for dy in [-1,0,1] if not y or dy != y %}
 {% for dx in [-1,0,1] if not x or dx != x %}
 {% set unused = taps.append((dy,dx)) %}
 {% endfor %}
 {% endfor %}
 pixel_{{ tag }}:
 {% if interleaved %}
 SET LR7 {{ starts[idx] }} ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ; SET LR8 CR1 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% else %}
 SET LR7 {{ starts[idx] }} ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% endif %}
 {% if precise %}
 SET LR6 CR0 ;;
 {{ offset('LR6', 1 + 25 * cout) }}
 LD.MULT.CYCLIC LR6 {{ cr.weights }} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
 {% endif %}
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_' ~ i, taps[i:i+2], native_pairs and i+1 < taps|length and i < 4) }}{% endfor %}
 {% if precise %}
 {{ offset('LR7', -(taps|length // 2 + taps|length % 2) * cout) }}
 {{ offset('LR7', 1 + 25 * cout) }}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_low_' ~ i, taps[i:i+2]) }}{% endfor %}
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; BEQ LR0 CR0 advance ;;
{% endmacro %}
{% macro dispatch(y) %}
 BEQ LR2 CR0 pixel_{{ y+1 }}_0 ;;
 BEQ LR2 {{ cr.v9 }} pixel_{{ y+1 }}_2 ;;
 {% if in0_d3 > 2 %}{{ pixel(y,0) }}{% endif %}
 {{ pixel(y,-1) }}
 {{ pixel(y,1) }}
{% endmacro %}
 INC LR11 128 ; INC LR12 64 ; DEC LR15 1 ;;
 SET LR3 LR15 ;;
 stage:
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; INC LR3 1 ;;
  MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; BLT.S LR3 {{ cr.v13 }}{{ '.L' if native_pairs else '' }} stage ;;
 SET LR3 CR0 ;;
 row:
 SET LR2 CR0 ;;
 col:
 SUB LR4 LR3 {{ cr.v11 }} ; ADD LR5 LR3 {{ cr.v11 }} ; BEQ LR1 CR0 top ;;
 BEQ LR1 {{ cr.v10 }} bottom ;;
 {% if in0_d2 > 2 %}{{ dispatch(0) }}{% endif %}
 top:
 {{ dispatch(-1) }}
 bottom:
 {{ dispatch(1) }}
 advance:
 INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.v9 }} col ;;
 INC LR1 1 ; BLT.S LR1 {{ cr.v10 }} row ;;
 HALT ;;
{% elif depthwise and stride == 1 and kh == 3 and kw == 3 and padding == 1 and ib == 1 and ob == 1 and in0_d2 > 2 and in0_d3 > 2 %}
{% macro dw_pixel(y, x) %}
dw_{{y}}_{{x}}:
    SET LR5 CR0 ; SET LR14 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% for dy in range(3) %}
{% for dx in range(3) %}
{% if not (y == 0 and dy == 0 or y == 2 and dy == 2 or x == 0 and dx == 0 or x == 2 and dx == 2) %}
    SET LR9 LR12 ;;
    {{ offset('LR9', dy * in0_d3 + dx) }}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% else %}
    INC LR5 2 ;;
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B dw_advance ;;
{% endmacro %}
{% macro dw_dispatch(y) %}
    BEQ LR10 CR0 dw_{{y}}_0 ;;
    BEQ LR10 LR13 dw_{{y}}_2 ;;
    B dw_{{y}}_1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR12', -in0_d3 - 1) }}
    SET LR15 CR0 ; SET LR13 CR0 ;;
    {{ offset('LR15', out0_d2 - 1) }}
    {{ offset('LR13', out0_d3 - 1) }}
dw_row:
    SET LR10 CR0 ;;
dw_col:
    BEQ LR2 CR0 dw_top ;;
    BEQ LR2 LR15 dw_bottom ;;
    {{ dw_dispatch(1) }}
dw_top:
    {{ dw_dispatch(0) }}
dw_bottom:
    {{ dw_dispatch(2) }}
{% for y in range(3) %}{% for x in range(3) %}{{ dw_pixel(y,x) }}{% endfor %}{% endfor %}
dw_advance:
    INC LR1 1 ; INC LR12 1 ; INC LR10 1 ;;
    BGE.S LR10 {{ cr.v10 }} dw_next_row ;;
    B dw_col ;;
dw_next_row:
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.v9 }} dw_row ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * (in0_d3 + 1) * ib) }}
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ; SET LR14 CR0 ;;
{% for b in range(ob) %}
    {% if b > 0 %}SET LR14 CR0 ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR9 LR4 ; SET LR13 CR0 ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
{% if depthwise %}
    {{ offset('LR9', b) }}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {{ offset('LR9', -b) }}
{% else %}
{% for c in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR8 CR0 ;;
{% if c > 0 and in0_d1 - c * 128 < 128 %}
    SET LR15 CR0 ;; {{ offset('LR15', in0_d1 - c * 128 - 1) }}
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}_{{c}}:
{% if not compact %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
{% endif %}
{% if c > 0 and in0_d1 - c * 128 < 128 %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
    INC LR8 1 ; BLT.S LR8 LR15 ic_{{b}}_{{c}} ;;
{% else %}
    SET LR15 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{c}} ;;
{% endif %}
{% if not loop.last %}
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    {{ offset('LR9', 1 - ib) }}
{% endif %}
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', (1 if compact else 2) * (1 if depthwise else in0_d1)) }}
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ; {{ offset('LR9', ib) }}
    BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', in0_d3 * ib) }}
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}{{ offset('LR12', stride * ib) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
    {{ offset('LR12', stride * ib * (in0_d3 - out0_d3)) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    HALT ;;
{% endif %}
