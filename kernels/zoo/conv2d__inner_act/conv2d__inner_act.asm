{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% set dot = cin == 128 and cout == 128 and in0_d3 <= 32 and 3 <= in0_d2 <= 127 and stride == 1 and padding == 1 and kh == 3 and kw == 3 %}
{% if dot %}
    {# Transpose one input scanline at a time. First pack four width
       vectors into a row, then scatter four channels per multiply. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR11 128 ; INC LR12 128 ; INC LR13 128 ;;
    INC LR12 128 ; INC LR13 128 ; INC LR1 31 ;;
    INC LR13 128 ; SET LR15 CR0 ;;
    INC LR15 31 ; SET LR10 {{ cr.v10 }} ;;
    DEC LR10 1 ; SET LR14 CR0 ;;
    INC LR14 1 ;;
dot_pack_y:
    SET LR3 LR2 ; SET LR4 CR0 ;;
    DEC LR4 1 ; DEC LR3 {{ in0_d2 }} ;;
dot_pack_c:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR8 CR0 ; INC LR3 {{ in0_d2 }} ;;
{% for slot in ['LR0', 'LR11', 'LR12', 'LR13'] %}
{% if loop.first %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; INC LR3 {{ in0_d2 }} ; DEC LR8 1 ;;
{% endif %}
    MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 off on LR8
{%- if not loop.last %} ; INC LR8 1 {% if loop.index == 1 %}; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR12 ; INC LR3 {{ in0_d2 }} {% elif loop.index == 2 %}; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR13 ; INC LR3 {{ in0_d2 }} {% endif %}
{%- else %} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.staged }} LR4 ; INC LR4 1 ; BLT.S LR4 {{ cr.tail }} dot_pack_c
{%- endif %} ;;
{% endfor %}
    SET LR6 CR0 ; SET LR7 {{ cr.v11 }} ; SET LR8 CR0 ;;
    SET LR4 LR2 ;;
dot_transpose_x:
    SET LR5 CR0 ; SET LR9 CR0 ; SET LR3 {{ cr.v12 }} ; LD.MULT.CYCLIC LR0 {{ cr.staged }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD2 4 ; INC LR5 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR5 {{ cr.staged }} LR0 ;;
dot_transpose_c:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD2 4 ; INC.MODP2 LR5 LR14 5 ; ADDBI LRD2 4 ; INC LR9 1 ; LD.MULT.CYCLIC LR5 {{ cr.staged }} LR0 ; BLT.S LR9 LR15 dot_transpose_c ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR1 ; INC LR1 1 ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 LR10 dot_transpose_x ;;
    SET LR2 LR4 ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.offsets }} dot_pack_y ;;

    SET LR1 CR0 ; SET LR2 CR0 ; SET LR12 {{ cr.offsets }} ;;
    SET LR4 CR0 ; DEC LR1 1 ;;
    INC LR4 32 ;;
dot_y:
    SET LR7 CR0 ;;
dot_x:
    SET LR5 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% for dy in [-1, 0, 1] %}
{% set y = loop.index0 %}
{% if dy %}
    BEQ LR2 {{ 'CR0' if dy < 0 else 'LR12' }} dot_skip_y{{ y }} ;;
{% endif %}
{% for dx in [-1, 0, 1] %}
{% set tag = y ~ '_' ~ loop.index0 %}
{% if dx %}
    BEQ LR7 {{ 'CR0' if dx < 0 else 'LR10' }} dot_skip_{{ tag }} ;;
{% endif %}
    SET LR6 LR4 ; SET LR8 CR0 ;;
    {{ offset('LR6', dy * in0_d3 + dx) }}
    LD.MULT.CYCLIC LR6 {{ cr.staged }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ;;
dot_c_{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} dot_c_{{ tag }} ;;
{% if dx %}
    B dot_next_{{ tag }} ;;
dot_skip_{{ tag }}:
    INC LR5 128 ;;
dot_next_{{ tag }}:
{% endif %}
{% endfor %}
{% if dy %}
    B dot_next_y{{ y }} ;;
dot_skip_y{{ y }}:
    INC LR5 192 ;;
    INC LR5 192 ;;
dot_next_y{{ y }}:
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; INC LR7 1 ; BLT.S LR7 LR10 dot_x ;;
    INC LR2 1 ; BLT.S LR2 LR12 dot_y ;;
    HALT ;;
{% elif in0_d3 <= 128 and stride == 1 and padding == 1 and kh == 3 and kw == 3 %}
{# Compact coefficient rows omit the residual digit on selected columns. #}
{% set compact = 3 if in0_d1 >= 128 and in0_d3 <= 64 else (1 if in0_d1 >= 128 else 0) %}
{% set packed = compact == 3 and ob == 1 and in0_d3 <= 61 and 3 <= in0_d2 <= 127 %}
{% set two_tiles = in0_d3 > 32 %}
{% set pc = ((in0_d1 + 2) // 3) * 3 %}
{# Put three channels from the same input row into separate 32-lane groups.
   Use one tile for a row up to 32 columns; wider rows use two overlapping tiles.
   The store masks unused lanes before quantization and reserves lane 127 as zero. #}
{% macro stage_tile(windows, tile_ds) %}
    MULT.RC.VE {{ windows[0] }} CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 off on LR8 ; SET LR8 CR0 ;;
    MULT.RC.VE {{ windows[1] }} CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 off on LR8 ; INC LR8 1 ;;
    MULT.RC.VE {{ windows[2] }} CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 off on LR8 ; INC LR8 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ tile_ds }} {{ qi }} {{ cr.staged }} LR4 ;;
{% endmacro %}
{# A single activation load feeds all three horizontal taps.
   Use a constant zero at the edges, not padded data. #}
{% macro row_taps(tag, left, right) %}
    SET LR6 LR2 ;;
{% for ky in range(3) %}
    BLT.S LR6 CR0 reuse_skip_{{tag}}_{{ky}} ;;
    BGE.S LR6 {{ cr.v9 }} reuse_skip_{{tag}}_{{ky}} ;;
{% if packed %}
    SET LR5 CR0 ;;
    {{ offset('LR5', 2 + 3*pc*ky) }}
{% endif %}
    SET LR9 LR6 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
reuse_ic_{{tag}}_{{ky}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% for src in [left, 'LR7', right] %}
{% set last_tap = loop.last %}
{% for digit in range(1 if (compact == 3 or (compact and 1 <= loop.index0 <= compact)) else 2) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if last_tap and loop.last %}; INC LR9 {{ in0_d2 }} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} reuse_ic_{{tag}}_{{ky}} {% endif %};;
{% endfor %}
{% endfor %}
{% if not packed %}
    B reuse_next_{{tag}}_{{ky}} ;;
reuse_skip_{{tag}}_{{ky}}:
    ADD LR5 LR5 {{ cr.offsets }} ;;
reuse_next_{{tag}}_{{ky}}:
{% else %}
reuse_skip_{{tag}}_{{ky}}:
{% endif %}
    INC LR6 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 {{ cr.v10 }} ; SET LR12 {{ cr.v9 }} ;;
    DEC LR10 1 ; DEC LR12 1 ; DEC LR1 1 ;;
reuse_y:
{% if packed %}
    BLT.S LR2 CR0 skip_pack ;;
    SET LR6 LR2 ;;
    INC LR6 2 ;;
    BGE.S LR6 {{ cr.v9 }} skip_pack ;;
    SET LR15 LR2 ; SET LR4 CR0 ; SET LR14 CR0 ;;
    SET LR12 LR2 ; DEC LR4 1 ;;
    INC LR12 2 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR5 CR0 ;;
    INC LR11 128 ; INC LR13 128 ;;
    INC LR13 128 ;;
{% if two_tiles %}
    INC LR14 29 ; INC LR5 157 ;;
    SET LR9 LR5 ;;
    INC LR9 128 ;;
{% endif %}
pack_rows:
    SET LR3 LR15 ; SET LR10 CR0 ;;
pack_channels:
    SET LR6 LR3 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    INC LR6 {{ in0_d2 }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR11 ;;
    INC LR6 {{ in0_d2 }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
    {{ stage_tile(['LR0', 'LR11', 'LR13'], cr.tail ~ '.H') }}
    {% if two_tiles %}{{ stage_tile(['LR14', 'LR5', 'LR9'], cr.full ~ '.H') }}{% endif %}
    INC LR3 {{ 2 * in0_d2 }} ;;
    INC LR3 {{ in0_d2 }} ; INC LR10 1 ; BLT.S LR10 {{ cr.v11 }} pack_channels ;;
    {% if in0_d1 % 3 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% if in0_d1 % 3 == 2 %} INC LR3 {{ in0_d2 }} ;; {% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR13 ;;
    {{ stage_tile(['LR0', 'LR11', 'LR13'], cr.tail ~ '.H') }}
    {% if two_tiles %}{{ stage_tile(['LR14', 'LR5', 'LR9'], cr.full ~ '.H') }}{% endif %}
    {% endif %}
    INC LR15 1 ; BLT.S LR15 LR12 pack_rows ;;
    SET LR10 {{ cr.v10 }} ; SET LR12 {{ cr.v9 }} ;;
    DEC LR10 1 ; DEC LR12 1 ;;
skip_pack:
{% endif %}
    SET LR7 CR0 ;;
reuse_x:
{% if packed %}
    BLT.S LR2 CR0 unpacked_pixel ;;
    SET LR6 LR2 ; SET LR15 CR0 ;;
    INC LR6 2 {% if two_tiles %}; INC LR15 30 {% endif %};;
    BGE.S LR6 {{ cr.v9 }} unpacked_pixel ;;
    SET LR9 CR0 ; SET LR4 LR7 ; SET LR5 CR0 ;;
{% if two_tiles %}
    BLT.S LR7 LR15 packed_selectors ;;
    DEC LR4 29 ; INC LR9 1 ;;
packed_selectors:
{% endif %}
    {# Three adjacent selectors per row, then the same selectors at +32 and +64. #}
    SET LR3 LR4 ; SET LR6 LR4 ; SET LR8 LR4 ;;
    DEC LR3 1 ; INC LR6 1 ; INC LR8 31 ;;
    SET LR10 LR8 ; SET LR11 LR8 ; SET LR12 LR8 ;;
    INC LR10 1 ; INC LR11 2 ; INC LR12 32 ;;
    SET LR14 LR12 ; SET LR15 LR12 ;;
    INC LR14 1 ; INC LR15 2 ;;
    BNE LR7 CR0 packed_check_right ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    INC LR3 127 ; INC LR8 127 ; INC LR12 127 ;;
packed_check_right:
    SET LR13 {{ cr.v10 }} ;;
    DEC LR13 1 ;;
    BNE LR7 LR13 packed_bias ;;
    SET LR6 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    INC LR6 127 ; INC LR11 127 ; INC LR15 127 ;;
packed_bias:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
packed_ic:
    {# One activation load supplies nine streamed coefficient rows. #}
    LD.MULT R0 LR9 {{ cr.staged }} ;;
{% for src in ['LR3', 'LR4', 'LR6', 'LR8', 'LR10', 'LR11', 'LR12', 'LR14', 'LR15'] %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR9 {{ 2 if two_tiles else 1 }} ; BLT.S LR5 {{ cr.v12 }} packed_ic {% endif %};;
{% endfor %}
    SET LR10 {{ cr.v10 }} ; SET LR12 {{ cr.v9 }} ;;
    DEC LR10 1 ; DEC LR12 1 ; B reuse_store_0 ;;
unpacked_pixel:
{% endif %}
    SET LR3 LR7 ; SET LR15 LR7 ; SET LR5 CR0 ;;
    DEC LR3 1 ; INC LR15 1 ;;
{% for b in range(ob) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% if in0_d3 > 1 %}
    BEQ LR7 CR0 reuse_left_{{b}} ;;
    BEQ LR7 LR10 reuse_right_{{b}} ;;
    {{ row_taps(b ~ '_mid', 'LR3', 'LR15') }}
    B reuse_store_{{b}} ;;
reuse_right_{{b}}:
    {{ row_taps(b ~ '_right', 'LR3', 'CR0') }}
    B reuse_store_{{b}} ;;
reuse_left_{{b}}:
    {{ row_taps(b ~ '_left', 'CR0', 'LR15') }}
{% else %}
    {{ row_taps(b ~ '_single', 'CR0', 'CR0') }}
{% endif %}
reuse_store_{{b}}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
    INC LR7 1 ; BLT.S LR7 LR10 reuse_x ;;
    INC LR2 1 ;;
    BLT.S LR2 LR12 reuse_y ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * chunks) }}
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR13 CR0 ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
    SET LR9 LR4 ; SET LR15 LR7 ; SET LR8 CR0 ;;
{% if chunks > 1 %}
    SET LR0 CR0 ;; INC LR0 128 ;;
    BLT.S LR15 LR0 lane_{{b}} ;;
    DEC LR15 128 ; INC LR9 1 ;;
lane_{{b}}:
    SET LR0 CR0 ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; {{ offset('LR9', in0_d2 * chunks) }}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}} ;;
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', 2 * in0_d1) }}
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', chunks) }}
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
    {{ offset('LR12', stride * chunks) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    HALT ;;
{% endif %}
