{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set n = 9 * cin %}
{% set precise = cout <= 32 %}
{% set tiles = (h*w+127)//128 %}
{% macro setint(reg, v) %}
    SET {{reg}} CR0 ;;
{% for i in range(0,v|abs,255) %}
    {{'INC' if v > 0 else 'DEC'}} {{reg}} {{[255,(v|abs)-i]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro slide(dy) %}
{% set d = dy*w %}
{% set main = ((d+8)//16)*16 %}
{% set rem = d-main %}
{% set side = 'LR2' if dy < 0 else 'LR3' %}
{% set a = 'LR2' if dy < 0 else 'LR1' %}
{% set b = 'LR1' if dy < 0 else 'LR3' %}
{% if rem %}
{# Shift a two-row window by a small residual. Preserve the input slots. #}
    LD.MULT.CYCLIC LR7 {{cr.in0}} LR1 ;;
{% for s in range(((rem|abs)+2)//3) %}
{% set r = [3,(rem|abs)-s*3]|min * (1 if rem>0 else -1) %}
{% for slot in ([a,b] if rem>0 else [b,a]) %}
    SET LR14 {{slot}} ;;
    {{'INC' if r>0 else 'DEC'}} LR14 {{r|abs}} ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR15 ;;
    LD.MULT.CYCLIC LR15 {{cr.patches}} {{slot}} ;;
{% endfor %}
{% endfor %}
{% endif %}
    LD.MULT R0 LR8 {{cr.masks}} ; SET LR14 {{['LR10','LR11','LR12'][dy+1]}} ;;
{% for dx in [-1,0,1] %}
    MULT.RC.VV LR14 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR9 ; INC LR8 1 ; INC LR14 1 {% if not loop.last %}; LD.MULT R0 LR8 {{cr.masks}}{% endif %} ; INC LR9 1 ;;
{% endfor %}
{% endmacro %}
{% macro neighbor(dy) %}
{% set slot = 'LR2' if dy<0 else 'LR3' %}
{% set tag = dy+1 %}
    {{'BEQ LR4 CR0' if dy<0 else 'BEQ LR4 '~cr.last_tile}} zero_{{tag}} ;;
    SET LR14 LR7 ;;
    {{'DEC' if dy<0 else 'INC'}} LR14 1 ;;
    LD.MULT.CYCLIC LR14 {{cr.in0}} {{slot}} ; B ready_{{tag}} ;;
zero_{{tag}}:
    LD.MULT.CYCLIC LR0 {{cr.masks}} {{slot}} ;;
ready_{{tag}}:
{% endmacro %}
{# Aligned widths need no residual shifts. Like the fork's gather, resolve
   the tile edges outside the input-channel loop. The spatial masks already
   zero every lane that would read a missing neighbor, so alias it to current. #}
{% macro aligned_gather() %}
    SET LR13 LR4 ; SET LR14 LR4 ; BEQ LR4 CR0 aligned_prev_ready ;;
    DEC LR13 1 ;;
aligned_prev_ready:
    BEQ LR4 {{cr.last_tile}} gather_aligned ;;
    INC LR14 1 ;;
gather_aligned:
    LD.MULT.CYCLIC LR13 {{cr.in0}} LR2 ; SET LR8 LR5 ; SET LR15 LR11 ;;
    LD.MULT.CYCLIC LR7 {{cr.in0}} LR1 ; ADD LR13 LR13 {{cr.tiles}} ;;
    LD.MULT.CYCLIC LR14 {{cr.in0}} LR3 ; ADD LR7 LR7 {{cr.tiles}} ;;
    LD.MULT R0 LR8 {{cr.masks}} ; ADD LR14 LR14 {{cr.tiles}} ;;
{% for tap in range(9) %}
    MULT.RC.VV LR15 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR9 ; INC LR9 1
    ; INC LR15 1
    {% if tap % 3 != 2 %}; INC LR8 1 ; LD.MULT R0 LR8 {{cr.masks}}{% elif loop.last %}; INC LR6 1 ; BLT.S LR6 {{cr.last_ic}} gather_aligned{% endif %} ;;
{% if tap in [2,5] %}
    SET LR15 {{'LR10' if tap == 2 else 'LR12'}} ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.masks}} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro mac(count, tag) %}
    LD.MULT R0 LR10 {{cr.weights}} ; SET LR12 LR2 ;;
{% if count > 1 %}
mac_{{tag}}:
    MULT.RC.VE LR0 LR12 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR12 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.patches}} LR0 ; BLT.S LR12 {{'LR13' if count == 128 else 'LR14'}} mac_{{tag}} ;;
{% endif %}
{% if count == 128 %}
    MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR6 1 ; INC LR9 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR9 {{cr.patches}} LR0 ; BLT.S LR6 LR3 panels_{{tag}} ;;
{% else %}
    MULT.RC.VE LR0 LR12 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR12 1 ; INC LR9 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR9 {{cr.patches}} LR0 ;;
{% endif %}
{% endmacro %}
    {{setint('LR0',0)}}
    {{setint('LR1',128)}}
    {{setint('LR2',0)}}
    {{setint('LR3',256)}}
    {{setint('LR4',0)}}
    {{setint('LR5',1)}}
tile:
{% for dy in [-1,0,1] %}
    {{setint('LR' ~ (dy+11),126+((dy*w+8)//16)*16)}}
{% endfor %}
    SET LR7 LR4 ; SET LR9 LR0 ; SET LR6 LR0 ;;
    DEC LR9 1 ;;
{% if w % 16 == 0 %}
    {{aligned_gather()}}
{% else %}
gather:
    SET LR8 LR5 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR1 ;;
    {{neighbor(-1)}}{{neighbor(1)}}
    {{slide(0)}}
    {{slide(-1)}}
    {{slide(1)}}
    ADD LR7 LR7 {{cr.tiles}} ; INC LR6 1 ; BLT.S LR6 {{cr.last_ic}} gather ;;
{% endif %}
    {{setint('LR13',125)}}
    SET LR15 {{cr.ntaps}} ;;
    LD.MULT.CYCLIC LR0 {{cr.masks}} LR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR15 ;;
    SET LR10 LR0 ; SET LR11 LR4 ; DEC LR2 1 ;;
    {{setint('LR8',127)}}
    {{setint('LR3',n//128-1)}}
    {{setint('LR14',n%128-3)}}
channel:
    SET LR9 LR0 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{cr.patches}} LR0 ; INC LR10 1 ;;
{% for digit in range(2 if precise else 1) %}
{% if digit %}    SET LR9 LR0 ; LD.MULT.CYCLIC LR9 {{cr.patches}} LR0 ;;{% endif %}
{% if n >= 128 %}
    SET LR6 LR0 ;;
panels_full{{digit}}:
    {{mac(128,'full' ~ digit)}}
{% endif %}
{% if n%128 %}{{mac(n%128,'tail' ~ digit)}}{% endif %}
{% endfor %}
{% if (h*w)%128 %}
    BEQ LR4 {{cr.last_tile}} tail_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR11 ; B stored ;;
{% if (h*w)%128 %}
tail_store:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR11 ;;
{% endif %}
stored:
    ADD LR11 LR11 {{cr.tiles}} ; BLT.S LR10 {{cr.wrows}} channel ;;
    SET LR2 CR0 ; INC LR5 9 ; INC LR4 1 ;;
    SET LR3 LR1 ; BLT.S LR4 {{cr.tiles}} tile_continue ;;
    HALT ;;
tile_continue:
    INC LR3 128 ; B tile ;;
{% if false %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% if in0_d3 <= 128 and stride == 1 and padding == 1 and kh == 3 and kw == 3 %}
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
    MULT.RC.VE {{ windows[2] }} CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 off on LR8 ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ tile_ds }} {{ qi }} {{ cr.staged }} LR4 ;;
    INC LR4 1 ;;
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
    DEC LR10 1 ; DEC LR12 1 ;;
reuse_y:
{% if packed %}
    BLT.S LR2 CR0 skip_pack ;;
    SET LR6 LR2 ;;
    INC LR6 2 ;;
    BGE.S LR6 {{ cr.v9 }} skip_pack ;;
    SET LR15 LR2 ; SET LR4 CR0 ; SET LR14 CR0 ;;
    SET LR12 LR2 ;;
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
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.v10 }} reuse_x ;;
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
{% endif %}
