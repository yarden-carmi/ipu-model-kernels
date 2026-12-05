{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.tail ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% macro lut(table) %}
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}

{# Build the dyadic coefficients from nearby powers of two. #}
{% macro power(delta,slot) %}
{% for i in range(delta) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} {{ slot }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro coefficient(base,unit,count) %}
    LD.MULT R0 {{ base }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 {{ unit }} {{ cr.tmp }} ;;
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ unit }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    INC LR6 5 ; INC LR11 6 ; SET LR2 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR1 ; SET LR5 CR0 ;;
{{ power(1,'LR7') }}
{{ power(4,'LR6') }}
{{ power(4,'LR5') }}
{{ power(4,'LR11') }}
    LD.MULT R0 LR6 {{ cr.tmp }} ; SET LR9 CR0 ;;
    INC LR9 9 ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
{% endfor %}
{{ coefficient('LR7','LR6',4) }}
{{ coefficient('LR5','LR11',5) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR9 CR0 ;;
    INC LR9 7 ;;
{% for i in range(1) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR9{% endif %} ;;
{% endfor %}
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR8 {{ cr.tileconst }}.L ;;
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR13 ; INC LR13 128 ; DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ; SET LR10 LR13 ; SET LR11 LR13 ;;
    SUB LR5 LR7 CR1 ; INC LR10 128 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; SET LR11 CR0 ;;
{% macro exp_store(ds, load='', first_load='', second_load='') %}
{{ lut(cr.lut_exp2) }}
{# Two dyadic terms approximate log2(e)/2 with relative error below 5e-5. #}
{% for index in ['LR0','LR13','LR10'] %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST {{ first_load }}{% endif %} ;;
    MULT.RC.VE {{ index }} LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {{ load }}{% else %} {{ second_load }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% set act = 'relu' if act_out0 | default('identity') == 'identity' else act_out0 %}
{% macro store(ds, slot, extra='', fmt=root, tag='tail') %}
    SET LR10 {{ cr.qf_in0 }}.L ; SET LR9 CR0 ;;
    DEC LR10 128 ; INC LR9 56 ;;
    DEC LR10 128 ;;
    BLT.S LR10 LR9 fine_input_{{ tag }} ;;
    SET LR9 LR11 ; SET LR10 CR0 ;;
    INC.MODP2 LR9 CR0 5 ; INC LR10 28 ;;
    BLT.S LR9 LR10 no_adjust_{{ tag }} ;;
    B do_adjust_{{ tag }} ;;
fine_input_{{ tag }}:
    SET LR9 LR11 ; SET LR10 CR0 ;;
    INC.MODP2 LR9 CR0 3 ; INC LR10 4 ;;
    BLT.S LR9 LR10 no_adjust_{{ tag }} ;;
do_adjust_{{ tag }}:
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 7 ; INC LR10 128 ;;
    INC LR10 128 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR10 ;;
    INC LR9 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.tmp }} LR9 ;;
    LD.MULT R1 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV {{ slot }} R1 0 LR0 {{ ds }} {{ fmt }} ; ACC.SUB ; B store_adjusted_{{ tag }} ;;
no_adjust_{{ tag }}:
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ;;
store_adjusted_{{ tag }}:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.out_stride }}.H {{ cr.exps }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
{% macro sum_recip(ds, slot, first, extra='', offset='LR0', fmt=root) %}
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VS {{ slot }} 0 LR0 {{ ds }} {{ fmt }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ fmt }} {{ cr.tmp }} {{ offset }} {{ extra }} ;;
{% endmacro %}

generic_row:
{% set label = 'generic' %}
    SET LR4 LR2 ;;
{{ clear() }}
    ADD LR9 LR2 LR8 ; DEC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; DEC LR9 1 ; BEQ LR8 CR0 {{ label }}_max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BEQ LR4 LR9 {{ label }}_max_tail ;;
{{ label }}_max_next:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR4 LR9 {{ label }}_max_next ;;
{{ label }}_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ;;
    B {{ label }}_max_ready ;;
{{ label }}_max_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
{{ label }}_max_ready:
    SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    SUB LR4 LR2 CR1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 9 ; INC LR10 128 ;;
    INC LR10 128 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR10 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SUB LR3 LR0 CR1 ; BEQ LR8 CR0 {{ label }}_exp_tail ;;
{{ label }}_exp_loop:
{{ exp_store(full, '; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR5 ' ~ label ~ '_exp_loop') }}
{{ label }}_exp_tail:
{{ exp_store(tail, '; INC LR3 1') }}
{{ label }}_exp_ready:

{# Square the roots and take the reciprocal of their row sum. #}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ; SET LR3 CR0 ; BEQ LR8 CR0 {{ label }}_sum_tail ;;
{{ label }}_sum_loop:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BLT.S LR3 LR7 {{ label }}_sum_loop ;;
{{ label }}_sum_tail:
{{ sum_recip(tail, 'LR0', false) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR4 LR11 ; SET LR3 CR0 ;;

    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; BEQ LR8 CR0 {{ label }}_normalize_tail ;;
{{ label }}_normalize_loop:
{% macro normalize(ds, next_label='') %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.exps }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.exps }}{% if not next_label %} ; ADD LR2 LR2 {{ cr.tileconst }}.L{% endif %} ;;
{{ store(ds, 'LR0', '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; INC LR3 1 ; BLT.S LR3 LR7 ' ~ next_label if next_label else '', tag='loop' if next_label else 'tail') }}
{% endmacro %}
{{ normalize(full, label ~ '_normalize_loop') }}
{{ label }}_normalize_tail:
{{ normalize(tail) }}
    ADD LR11 LR11 {{ cr.tileconst }}.L ; SET LR10 {{ cr.tileconst }}.L ;;
{% for i in range(7) %}
    ADD LR10 LR10 LR10 ;;
{% endfor %}
    BEQ LR11 LR10 transpose_start ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    BGT.S LR14 LR10 tile_extent_setup ;;
    BNE {{ cr.tileconst }}.L CR1 tile_extent_setup ;;
    BNE LR11 LR14 generic_row ;;
    B transpose_start ;;
tile_extent_setup:
    SET LR10 CR0 ; SET LR9 LR14 ;;
tile_extent:
    ADD LR10 LR10 {{ cr.tileconst }}.L ; DEC LR9 1 ;;
    BNE LR9 CR0 tile_extent ;;
    SET LR3 LR2 ;;
tile_remainder:
    BLT.S LR3 LR10 tile_remainder_done ;;
    SUB LR3 LR3 LR10 ; B tile_remainder ;;
tile_remainder_done:
    BNE LR3 CR0 generic_row ;;

transpose_start:
    SET LR13 LR2 ; SUB LR3 LR2 LR11 ; SET LR8 CR0 ;;
tile_row_index:
    BEQ LR3 CR0 tile_row_index_done ;;
    SUB LR3 LR3 {{ cr.tileconst }}.L ; INC LR8 1 ; B tile_row_index ;;
tile_row_index_done:
    SET LR3 LR8 ;;
    SET LR8 CR0 ;;
tile_channel_index:
    BLT.S LR3 LR14 tile_channel_done ;;
    SUB LR3 LR3 LR14 ; INC LR8 1 ; B tile_channel_index ;;
tile_channel_done:
    SET LR10 CR0 ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
tile_chunk_loop:
    BLT.S LR3 LR1 tile_chunk_done ;;
    DEC LR3 128 ; INC LR10 1 ; B tile_chunk_loop ;;
tile_chunk_done:
    SET LR1 CR0 ;;
tile_batch_loop:
    BLT.S LR8 LR12 tile_batch_done ;;
    SUB LR8 LR8 LR12 ; INC LR1 1 ; B tile_batch_loop ;;
tile_batch_done:
    SET LR2 LR10 ; SET LR3 LR14 ;;
    SET LR10 CR0 ;;
tile_blocks_loop:
    INC LR10 1 ; DEC LR3 128 ;;
    BGT.S LR3 CR0 tile_blocks_loop ;;
tile_channel_offset:
    BEQ LR8 CR0 tile_channel_offset_done ;;
    ADD LR2 LR2 LR10 ; DEC LR8 1 ; B tile_channel_offset ;;
tile_channel_offset_done:
    BEQ LR1 CR0 tile_batch_offset_done ;;
tile_batch_offset:
    SET LR3 LR15 ;;
tile_batch_columns:
    ADD LR2 LR2 {{ cr.out_stride }}.L ; DEC LR3 1 ;;
    BNE LR3 CR0 tile_batch_columns ;;
    DEC LR1 1 ;;
    BNE LR1 CR0 tile_batch_offset ;;
tile_batch_offset_done:
    SET LR9 CR0 ; SET LR3 LR11 ;;
tile_count:
    BEQ LR3 CR0 tile_count_done ;;
    SUB LR3 LR3 {{ cr.tileconst }}.L ; INC LR9 1 ; B tile_count ;;
tile_count_done:
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
transpose_column:
    SET LR1 LR10 ; SET LR3 LR9 ;;
    INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
transpose_row:
    LD.MULT R0 LR1 {{ cr.exps }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.out_stride }}.H ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT R0 LR1 {{ cr.exps }} ; ADD LR1 LR1 {{ cr.tileconst }}.L ; DEC LR3 1 ;;
    BEQ LR3 CR0 transpose_store ;;
transpose_row_next:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.out_stride }}.H ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT R0 LR1 {{ cr.exps }} ; ADD LR1 LR1 {{ cr.tileconst }}.L ; DEC LR3 1 ; ADDBI LRD6 1 ; BGT.S LR3 CR1 transpose_row_next ;;
transpose_store:
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    BEQ LR9 LR3 transpose_store_full ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tileconst }}.H {{ qo }} {{ cr.out0 }} LR2 ; B transpose_stored ;;
transpose_store_full:
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR2 ;;
transpose_stored:
    ADD LR2 LR2 {{ cr.out_stride }}.L ; INC LR8 1 ;;
    BEQ LR8 LR15 transpose_done ;;
    ADDBI LRD4 1 ;;
    BLT.S LR4 CR0 transpose_next_chunk ;;
    B transpose_column ;;
transpose_next_chunk:
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR10 1 ; B transpose_column ;;
transpose_done:
    SET LR2 LR13 ; SET LR11 CR0 ;;
    SET LR13 CR0 ;;
    SET LR7 {{ cr.tileconst }}.L ; INC LR13 128 ;;
    DEC LR7 2 ;;
    SUB LR5 LR7 CR1 ; SET LR8 {{ cr.tileconst }}.L ; SET LR6 CR0 ;;
    DEC LR8 1 ; INC LR6 5 ; BLT.S LR2 {{ cr.M }} generic_row ;;
    HALT ;;

{% if false %}

{% macro scale(ds, root_slot, exp_slot, extra='', fmt=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.exps }} {{ exp_slot }} {{ extra }} ;;
{% endmacro %}
{% macro pair_max() %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endmacro %}
pair_start:
    SET LR9 {{ cr.M }} ; SUB LR4 LR2 CR1 ;;
    DEC LR9 16 ; BLT.S CR0 LR9 pair_batch ;;
    B pair_remainder ;;
{% macro batch_exp(first=false, last=false) %}
    {% if first %}LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ;;{% endif %}
{{ pair_max() }}
{% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% endif %} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if loop.last %}; INC LR2 2{% endif %} ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ; INC LR3 1 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% elif not last %}; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro batch_normalize(extra='') %}
    LD.MULT.CYCLIC LR5 {{ cr.roots }} LR10 ; INC LR5 1 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR11 ; INC LR5 1 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(full, 'LR10', 'LR0') }}
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.exps) }}
{{ store(full, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.exps) }}
{{ store(full, 'LR11', extra) }}
{% endmacro %}
{# Switch tables once per four rows, retaining the roots in scratch. #}
pair_batch:
    SUB LR3 LR0 CR1 ; SET LR1 CR1 ; SUB LR5 LR0 CR1 ;;
{{ lut(cr.lut_exp2) }}
{% for i in range(9) %}
{{ batch_exp(loop.first, loop.last) }}
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
{% for i in range(9) %}
{{ batch_normalize('; BLT.S LR2 LR9 pair_batch' if loop.last else '') }}
{% endfor %}
    BEQ LR2 {{ cr.M }} pair_done ;;
pair_remainder:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; SET LR1 CR1 ;;
square_setup:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
pair_square_row:
{{ pair_max() }}
{% for i in range(3) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.LUT 3 {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.LUT 4 {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
{{ sum_recip(full, 'LR11', false, '; SUB LR4 LR2 CR1 ; ADD LR2 LR2 ' ~ cr.K) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(full, 'LR10', 'LR0', '; SET LR15 CR0') }}
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.exps ~ ' ; DEC LR15 1') }}
{{ store(full, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.exps ~ ' ; BEQ LR2 ' ~ cr.M ~ ' pair_square_last') }}
{{ store(full, 'LR11', '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; B pair_square_row') }}
pair_square_last:
{{ store(full, 'LR11') }}
pair_done:
    HALT ;;

fast_init:
    LD.MULT R0 LR6 {{ cr.tmp }} ; SET LR15 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR15 10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
{% for i in range(2) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR15 ; B pair_cube_coeff{% endif %} ;;
{% endfor %}
pair_mixed_init:
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR8 CR0 ; INC LR7 125 ;;
tiny_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 tiny_loop ;;
{{ lut(cr.lut_exp2) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR13 ;;
    SET LR9 {{ cr.M }} ; SET LR15 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR9 2 ;;
{% macro mixed_max(extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 {{ extra }} ;;
{% endmacro %}
    BEQ LR9 CR0 pair_mixed_prime ;;
    SET LR15 {{ cr.K }} ;;
pair_mixed_prime:
{{ mixed_max() }}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
pair_direct_row:
{{ lut(cr.lut_exp2) }}
{% set direct_q = cr.scratch_qf ~ '.H' %}
{% for i in range(2) %}
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; INC LR3 1{% endif %} ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ direct_q }} {{ cr.roots }} LR3 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% else %}; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ direct_q }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ direct_q }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ direct_q }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }} ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.in0 }} ; BEQ LR2 LR9 fast_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro fast_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ direct_q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ direct_q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ full }} {{ direct_q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ direct_q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
{{ fast_normalize('; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; SET LR3 CR0 ; INC LR15 2 ; BLT.S LR2 LR9 pair_direct_row') }}
    SET LR15 CR0 ; B pair_direct_row ;;
fast_last:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ fast_normalize() }}
    HALT ;;
unused_direct_row:
{# Cube the first chunk's roots, square the second's. Both reconstruct exp(x-max).
   Reduce the next row's maximum while loading this row's reciprocal. #}
{% set direct_q = root %}
{% for i in range(2) %}
    {% if loop.first %}MULT.RC.VV LR0 R0 0 LR0{% else %}MULT.VE LR0 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; INC LR3 1{% endif %} ;;
    {% if loop.first %}MULT.RC.VE LR0 LR13 0 LR0{% else %}MULT.EE LR13 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ direct_q }} {{ cr.roots }} LR3 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% else %}; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10{% endif %} ;;
{% endfor %}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.exps }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT R0 LR0 {{ cr.exps }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }} ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.in0 }} ; BEQ LR2 LR9 pair_direct_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro direct_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.roots }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.exps }} LR14 ;;
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.roots, fmt=direct_q) }}
{{ store(full, 'LR14', '; LD.MULT R0 LR1 ' ~ cr.exps, direct_q) }}
{{ store(full, 'LR11', extra, direct_q) }}
{% endmacro %}
{{ direct_normalize('; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; SET LR3 CR0 ; INC LR15 2 ; BLT.S LR2 LR9 pair_direct_row') }}
    SET LR15 CR0 ; B pair_direct_row ;;
pair_direct_last:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ direct_normalize() }}
    HALT ;;

pair_cube_coeff:
{{ lut(cr.lut_exp2) }}
{# log2(e)/3, approximated by dyadic terms before rounding to the input QF. #}
    SET LR5 CR0 ; SET LR3 CR0 ; SET LR7 CR1 ;;
    INC LR5 2 ; INC LR3 3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ power(1,'LR7') }}
{{ power(5,'LR6') }}
{{ power(2,'LR14') }}
{{ power(3,'LR5') }}
{{ power(3,'LR3') }}
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    SET LR14 LR13 ; SET LR3 CR0 ; B pair_mixed_init ;;

single_start:
    SET LR9 {{ cr.M }} ; SET LR1 CR1 ; DEC LR4 1 ;;
    DEC LR9 1 ; BEQ LR9 CR1 single_last ;;
{% macro single_max(extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 {{ extra }} ;;
{% endmacro %}
{% macro single_exp(extra='', prefetch='') %}
{{ single_max() }}
{{ exp_store(tail, extra, '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', prefetch) }}
{% endmacro %}
single_row:
{# Interleave two short rows so their root, reciprocal and scaled-root loads
   can issue alongside arithmetic for the other row. #}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
{{ single_exp('; LD.MULT R0 LR2 ' ~ cr.in0) }}
{{ single_max('; SET LR3 CR1') }}
{{ exp_store(tail, '', '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', '; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR10') }}
{{ sum_recip(tail, 'LR10', true, '; LD.MULT.CYCLIC LR1 ' ~ cr.roots ~ ' LR11') }}
{{ sum_recip(tail, 'LR11', true, '; LD.MULT R1 LR0 ' ~ cr.tmp, 'LR1') }}
{{ scale(tail, 'LR10', 'LR0', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
{{ scale(tail, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.exps) }}
{{ store(tail, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.exps) }}
{{ store(tail, 'LR11', '; BLT.S LR2 LR9 single_row') }}
    BEQ LR2 {{ cr.M }} single_done ;;
single_last:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
{{ single_exp() }}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ;;
{{ sum_recip(tail, 'LR10', true) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(tail, 'LR10', 'LR0') }}
    LD.MULT R0 LR0 {{ cr.exps }} ;;
{{ store(tail, 'LR10') }}
single_done:
    HALT ;;
{% endif %}
