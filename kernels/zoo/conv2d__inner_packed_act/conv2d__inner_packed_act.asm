{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set p0 = [1, 128 // in0_d3] | max %}
{% set ipack = p0 if in0_d2 % p0 == 0 else 1 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro rewind_output(tag, value) %}
{% if value > 8160 %}
    SET LR15 CR0 ;;
    {{ offset('LR15', value // 255) }}
rewind_{{tag}}:
    DEC LR1 255 ; DEC LR15 1 ; BLT.S CR0 LR15 rewind_{{tag}} ;;
    {{ offset('LR1', -(value % 255)) }}
{% else %}
    {{ offset('LR1', -value) }}
{% endif %}
{% endmacro %}
{% set dot = false %}
{% set dw = groups == cin and groups == cout %}
{% set vec = false %}
{% set spatial = false %}
{% if chunks == 2 and padding <= 1 and stride == 1 and kh == 3 and kw == 3 and cout <= 64 and cin % 2 == 0 %}
{# Weight rows pair two channels in their low and high halves. Preserve
   tap-major accumulation order while sharing each coefficient load. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 128 ;;
    INC LR14 128 ;;
    SET LR6 LR0 ; SET LR7 LR13 ; SET LR12 LR14 ;;
    INC LR6 64 ; INC LR7 64 ; INC LR12 64 ;;
{% if padding %}DEC LR2 2 ;;{% endif %}
pair_y:
    SET LR10 CR0 ;;
pair_x:
    SET LR5 CR0 ; SET LR4 LR2 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% for digit in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{{ '.FIRST' if loop.first else '' }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endfor %}
pair_ky:
{% if padding %}
    BLT.S LR4 CR0 pair_skip_y ;;
    BGE.S LR4 {{ cr.v11 }}.L pair_skip_y ;;
{% endif %}
{% for tap in range(3) %}
    SET LR15 LR10 ; SET LR9 LR4 ; SET LR8 CR0 ;;
    {{ offset('LR15', tap - padding) }}
{% if padding %}
    BLT.S LR15 CR0 pair_skip_x_{{tap}} ;;
    BGE.S LR15 {{ cr.v10 }}.L pair_skip_x_{{tap}} ;;
{% endif %}
    BLT.S LR15 LR13 pair_left_{{tap}} ;;
    DEC LR15 128 ; INC LR9 1 ;;
pair_left_{{tap}}:
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR13 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
pair_ic_{{tap}}:
    MULT.RC.VE LR0 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ADD LR9 LR9 {{ cr.offsets }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    MULT.RC.VE LR13 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR6 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR9 LR9 {{ cr.offsets }} ;;
    MULT.RC.VE LR7 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR13 ; BGE.S LR8 {{ cr.v13 }}.H pair_last_{{tap}} ;;
    MULT.RC.VE LR12 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR8 2 ; B pair_ic_{{tap}} ;;
pair_last_{{tap}}:
    MULT.RC.VE LR12 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; DEC LR5 1 ;;
{% if padding %}
    B pair_next_x_{{tap}} ;;
pair_skip_x_{{tap}}:
    ADD LR5 LR5 {{ cr.v12 }}.H ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
pair_next_x_{{tap}}:
{% endif %}
{% endfor %}
{% if padding %}
    B pair_next_y ;;
pair_skip_y:
{% for tap in range(3) %}
    ADD LR5 LR5 {{ cr.v12 }}.H {% if loop.last %}; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% endif %};;
{% endfor %}
pair_next_y:
{% endif %}
    INC LR4 2 ; INC LR11 1 ; BLT.S LR11 {{ cr.v11 }}.H pair_ky ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    {{ offset('LR1', out0_d2) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.v10 }}.H pair_x ;;
    {{ rewind_output('pair', out0_d2 * out0_d3 - 1) }}
    INC LR2 2 ; BLT.S LR2 {{ cr.v9 }}.H pair_y ;;
    HALT ;;
{% elif spatial %}
{% set sq = cr.full ~ '.H' %}
{# Broadcast four samples of one parity into four 32-lane pixel groups.
   Each parity plane has a zero tile at both ends for cyclic tap windows. #}
{% macro pack_plane(c, parity) %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR9 ; SET LR4 CR0 ; SET LR5 {{ cr.v10 }}.L ;;
    DEC LR4 {{ 2 - parity }} ; DEC LR5 {{ 4 - parity }} ;;
sp_pack_{{c}}_{{parity}}:
{% for i in range(4) %}
    MULT.EE LR4 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 16 on on LR{{i}} ; INC LR4 2 {% if loop.last %}; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR9 ; BLT.S LR4 LR5 sp_pack_{{c}}_{{parity}} {% endif %};;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR9 ;;
{% endmacro %}
{% macro spatial_taps(parity) %}
    LD.MULT.CYCLIC LR9 {{ cr.staged }} LR0 ; SET LR13 LR1 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.staged }} LR1 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.staged }} LR2 ;;
{% for k in range(kw) if (k - padding) % 2 == parity %}
{% set shift = 32 * ((k - padding) // 2) if loop.first else 32 %}
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} {% if shift %}; {{ 'INC' if shift > 0 else 'DEC' }} LR13 {{ shift | abs }} {% endif %};;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} {% if loop.last %}; ADD LR9 LR9 {{ cr.v11 }} {% endif %};;
{% endfor %}
{% endmacro %}
{% macro spatial_pixel() %}
    SET LR8 {{ cr.offsets }} ; LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0 ;;
{% for digit in range(6) %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ sq }} ; ACC.ADD{{ '.FIRST' if loop.first else '' }} {% if loop.first %}; INC LR4 32 {% endif %}{% if loop.last %}; INC LR12 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 {% else %}; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0 {% endif %};;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; DEC LR12 1 ;;
    {{ offset('LR15', -padding) }}
    {{ offset('LR14', -2 * padding) }}
sp_y:
    SET LR1 CR1 ; SET LR2 CR1 ; SET LR3 CR1 ;;
    INC LR2 1 ; INC LR3 2 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR6 LR15 ; SET LR7 LR14 ;;
    SET LR10 LR15 ;;
    {{ offset('LR10', kh - 1) }}
sp_pack_ky:
    BLT.S LR6 CR0 sp_pack_skip ;;
    BGE.S LR6 {{ cr.v9 }}.L sp_pack_skip ;;
    SET LR8 LR7 ;;
{% for c in range(cin) %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    INC LR8 1 ; LD.MULT R1 LR8 {{ cr.in0 }} ;;
    {{ pack_plane(c, 0) }}
    {{ pack_plane(c, 1) }}
{% if not loop.last %}ADD LR8 LR8 {{ cr.v13 }} ;;{% endif %}
{% endfor %}
    B sp_pack_next ;;
sp_pack_skip:
    ADD LR9 LR9 {{ cr.v12 }} ;;
sp_pack_next:
    INC LR6 1 ; INC LR7 2 ; BLT.S LR6 LR10 sp_pack_ky ;;

    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; INC LR3 128 ;;
    INC LR2 128 ; INC LR3 128 ; SET LR11 CR0 ;;
    INC LR3 128 ;;
sp_tile:
    SET LR10 CR0 ; SET LR9 LR11 ; SET LR6 LR15 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} ; SET LR7 LR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} {% if kh > 1 %}; INC LR7 {{ kh - 1 }} {% endif %};;
sp_conv_ky:
    BLT.S LR6 CR0 sp_conv_skip ;;
    BGE.S LR6 {{ cr.v9 }}.L sp_conv_skip ;;
{% for c in range(cin) %}
    {{ spatial_taps(0) }}
    {{ spatial_taps(1) }}
{% endfor %}
    B sp_conv_next ;;
sp_conv_skip:
    INC LR10 {{ 2 * kw * cin }} ; ADD LR9 LR9 {{ cr.v12 }} ; LD.MULT R0 LR10 {{ cr.weights }} ;;
sp_conv_next:
    INC LR6 1 ; BLT.S LR6 LR7 sp_conv_ky ;;
    {# Preserve both precision and exponent range when four pixels share
       a temporary row scale. Subtract each encoded digit before storing
       the next; reconstruct before the final activation and quantizer. #}
    SET LR8 {{ cr.offsets }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.staged }} LR8 ;;
{% for digit in range(5) %}
    LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ sq }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.staged }} LR8 ;;
{% endfor %}
    SET LR4 LR0 ;;
    DEC LR4 32 ;;
{% for i in range(4) %}
    {{ spatial_pixel() }}
{% endfor %}
    INC LR11 1 ; BLT.S LR11 {{ cr.v10 }}.H sp_tile ;;
    INC LR15 2 ; INC LR14 4 ; BLT.S LR15 {{ cr.v9 }}.H sp_y ;;
    HALT ;;
{% elif vec %}
{# Depthwise: accumulate a scanline per channel, then transpose in tiles. #}
{% set vc = 1 if dw else cin %}
{% set p = 16 if cout <= 16 else 32 %}
{% set tile = 128 // p %}
{% set scratchq = cr.full ~ '.H' %}
{% set nt = chunks if out0_d3 * stride > 128 else 1 %}
{% set fast_dw = chunks == 1 and stride == 2 and kh == 3 and padding == 1 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ; DEC LR3 1 ;;
    {{ offset('LR1', -padding) }}
    {{ offset('LR15', -padding * chunks) }}
vec_y:
    SET LR2 CR0 ;;
vec_chunk:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR9 128 ; INC LR10 128 ; INC LR11 128 ;;
    INC LR10 128 ; INC LR11 128 ; SET LR5 CR0 ;;
    {{ offset('LR5', cout * vc * 2) }}
    INC LR11 128 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} {{ 'LR10' if chunks == 1 else 'LR11' }} ; SET LR4 CR0 ; SET LR6 LR15 ;;
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% if fast_dw %}
    SET LR11 LR9 ; SET LR14 {{ cr.v10 }}.L ; DEC LR4 1 ;;
    DEC LR14 2 ;;
{% endif %}
vec_channel:
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 {% if not fast_dw %}; SET LR14 CR0 {% endif %};;
{% if fast_dw %}
    MULT.EE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR8 LR1 ; SET LR7 LR6 ;;
{% else %}
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% endif %}
vec_ic:
{% if dw and chunks == 1 %}
{% if not fast_dw %}SET LR8 LR1 ; SET LR7 LR6 ;;{% endif %}
{% for ky in range(kh) %}
{% if not fast_dw or ky == 0 %}
    BLT.S LR8 CR0 vec_dw_skip{{ky}} ;;
{% endif %}
{% if not fast_dw %}
    BGE.S LR8 {{ cr.v9 }}.L vec_dw_skip{{ky}} ;;
{% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ; SET LR12 LR9 ; SET LR13 CR0 ;;
{% if padding != 1 %}
    {{ offset('LR12', 1-padding) }}
{% endif %}
{% for dx in range(kw) %}
    MULT.RC.VE LR12 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {% if dx %}DEC LR13 127 ; INC LR12 1 {% else %}INC LR13 {{ 1 + ky*kw }} ; DEC LR12 1 {% endif %};;
    MULT.RC.VE LR12 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 128 {% if fast_dw and ky == kh - 1 and loop.last %}; ADD LR6 LR6 {{ cr.offsets }}.L ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.H {{ scratchq }} {{ cr.staged }} LR4 ; BLT.S LR4 LR14 vec_channel {% endif %};;
{% endfor %}
vec_dw_skip{{ky}}:
{% if not loop.last %}
    INC LR8 1 ; INC LR7 1 ;;
{% endif %}
{% endfor %}
{% if not fast_dw %}ADD LR6 LR6 {{ cr.offsets }}.L ;;{% endif %}
{% else %}
    SET LR8 LR1 ; SET LR7 LR6 ; SET LR13 CR1 ;;
    SET LR11 LR1 ;;
    INC LR11 {{ kh - 1 }} ;;
vec_ky:
    BLT.S LR8 CR0 vec_skip ;;
    BGE.S LR8 {{ cr.v9 }}.L vec_skip ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ; SET LR12 LR9 ;;
{% if chunks == 2 %}
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR10 ;;
{% if not fast_dw %}
{% if nt == 2 %}
    BEQ LR2 CR0 vec_first ;;
    SET LR12 LR10 ;;
vec_first:
{% endif %}
{% endif %}
    {{ offset('LR12', -padding) }}
{% for dx in range(kw) %}
    MULT.RC.VE LR12 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {% if dx %}; DEC LR13 127 ; INC LR12 1 {% endif %};;
    MULT.RC.VE LR12 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 128 ;;
{% endfor %}
    DEC LR13 127 ; B vec_ky_next ;;
vec_skip:
    INC LR13 {{ kw }} {% if chunks == 2 %}; INC LR7 1 {% endif %};;
vec_ky_next:
    INC LR8 1 ; INC LR7 1 ; BLT.S LR8 LR11 vec_ky ;;
    ADD LR6 LR6 {{ cr.offsets }}.L ; INC LR14 1 ;;
{% if vc > 1 %}
    BGE.S LR14 {{ cr.offsets }}.H vec_ic_done ;;
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; B vec_ic ;;
vec_ic_done:
    SET LR6 LR15 ;;
{% endif %}
{% endif %}
{% if nt == 2 %}
    BNE LR2 CR0 vec_last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ scratchq }} {{ cr.staged }} LR4 ; B vec_stored ;;
vec_last_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.H {{ scratchq }} {{ cr.staged }} LR4 ;;
vec_stored:
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.v10 }}.L vec_channel ;;
{% endif %}

    {# Transpose a tile: one gather per channel, then one aligned store per pixel. #}
    SET LR6 CR0 ; SET LR7 {{ cr.v10 }}.L ; SET LR14 CR0 ;;
    {{ offset('LR14', [128 // stride, out0_d3] | min) }}
{% if nt == 2 %}
    BEQ LR2 CR0 vec_tile_begin ;;
    {{ offset('LR14', out0_d3 - 2 * (128 // stride)) }}
vec_tile_begin:
{% endif %}
    SET LR10 {{ cr.v11 }} ; SET LR11 {{ cr.v11 }} ;;
{% if tile == 8 %}
    ADDBI LRD10 {{ 4 * stride }} ;;
    SET LR11 LR10 ; SET LR10 {{ cr.v11 }} ;;
{% endif %}
vec_tile:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 {{ cr.v13 }} ;;
    SET LR13 {{ cr.v12 }} ; LD.MULT.CYCLIC LR5 {{ cr.staged }} LR0 ; SET LR8 {{ cr.v10 }}.L ; DEC LR4 {{ p }} ;;
    DEC LR8 1 ;;
{% macro gather(advance) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ scratchq }} ; ACC.RESHAPE LRD10 LRD12 {{ 8 - tile }} ; {% if advance %}ADDBI LRD12 1 ; {% endif %}INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.staged }} LR0 ; BLT.S LR5 LR8 vec_gather ;;
{% endmacro %}
    {{ gather(false) }}
    B vec_tile_ready ;;
vec_gather:
    {{ gather(true) }}
vec_tile_ready:
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.v10 }}.H {{ cr.staged }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.staged }} LR0 ; SET LR8 CR0 ;;
    INC LR8 {{ 128 - p }} ;;
{% macro pixel() %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ cr.v10 }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; INC LR4 {{ p }} ;;
{% endmacro %}
{% if out0_d3 % tile == 0 %}
{% for x in range(tile) %}
    {{ pixel() }}
{% endfor %}
    BGE.S LR6 LR14 vec_chunk_end ;;
{% else %}
vec_pixel:
    {{ pixel() }}
    BGE.S LR6 LR14 vec_chunk_end ;;
    BLT.S LR4 LR8 vec_pixel ;;
{% endif %}
    ADDBI LRD10 {{ stride * tile }} ; B vec_tile ;;
vec_chunk_end:
{% if nt == 2 %}
    INC LR2 1 ; BLT.S LR2 CR1 vec_chunk ;;
{% endif %}
    INC LR1 {{ stride }} ; INC LR15 {{ stride * chunks }} ; BLT.S LR1 {{ cr.v9 }}.H vec_y ;;
    HALT ;;
{% elif dot %}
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
{% elif in0_d3 <= 128 and padding == 1 and kh == 3 and kw == 3 and (stride == 1 or (stride == 2 and in0_d3 % 2 == 0 and in0_d2 % 2 == 0)) %}
{# Compact coefficient rows omit the residual digit on selected columns. #}
{% set compact = (3 if in0_d3 == 32 else 1) if stride == 1 and cin >= 64 else 0 %}
{% set packed = false %}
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
    SET LR9 CR0 ; SET LR8 LR6 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
reuse_div_{{tag}}_{{ky}}:
    {% if ipack > 1 %}SET LR14 CR0 ;; INC LR14 {{ ipack }} ;; BLT.S LR8 LR14 reuse_odd_{{tag}}_{{ky}} ;;
    DEC LR8 {{ ipack }} ; INC LR9 1 ; B reuse_div_{{tag}}_{{ky}} ;;
reuse_odd_{{tag}}_{{ky}}:
    BEQ LR8 CR0 reuse_div_done_{{tag}}_{{ky}} ;;
    {{ offset('LR3', in0_d3) }}
    {{ offset('LR7', in0_d3) }}
    {{ offset('LR15', in0_d3) }}
    DEC LR8 1 ; B reuse_odd_{{tag}}_{{ky}} ;;
    {% else %}SET LR9 LR8 ;;{% endif %}
reuse_div_done_{{tag}}_{{ky}}:
    SET LR8 CR0 ;;
reuse_ic_{{tag}}_{{ky}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% for src in [left, 'LR7', right] %}
{% set last_tap = loop.last %}
{% for digit in range(1 if (compact == 3 or (compact and 1 <= loop.index0 <= compact)) else 2) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if last_tap and loop.last %}; INC LR9 {{ (in0_d2 + ipack - 1) // ipack }} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} reuse_ic_{{tag}}_{{ky}} {% endif %};;
{% endfor %}
{% endfor %}
    SET LR8 LR6 ;;
reuse_parity_{{tag}}_{{ky}}:
    SET LR8 LR8 ;;
    {% if ipack > 1 %}SET LR14 CR0 ;; INC LR14 {{ ipack }} ;; BLT.S LR8 LR14 reuse_restore_{{tag}}_{{ky}} ;;
    DEC LR8 {{ ipack }} ; B reuse_parity_{{tag}}_{{ky}} ;;
reuse_restore_{{tag}}_{{ky}}:
    BEQ LR8 CR0 reuse_restore_done_{{tag}}_{{ky}} ;;
    {{ offset('LR3', -in0_d3) }}
    {{ offset('LR7', -in0_d3) }}
    {{ offset('LR15', -in0_d3) }}
    DEC LR8 1 ; B reuse_restore_{{tag}}_{{ky}} ;;
    {% endif %}
reuse_restore_done_{{tag}}_{{ky}}:
    SET LR8 LR8 ;;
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
{% if stride == 2 %}    DEC LR10 1 ;;{% endif %}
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
{% if stride == 1 %}    BEQ LR7 LR10 reuse_right_{{b}} ;;{% endif %}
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
    {{ offset('LR1', (out0_d2 - 1) * ob) }}
    INC LR7 {{ stride }} ; BLT.S LR7 LR10 reuse_x ;;
    {{ rewind_output('reuse', (out0_d2 * out0_d3 - 1) * ob) }}
    INC LR2 {{ stride }} ;;
    BLT.S LR2 LR12 reuse_y ;;
    HALT ;;
{% else %}
{# An unpadded convolution's output shape guarantees every tap is in bounds. #}
{% set fixed_boundary = chunks > 1 and in0_d1 <= 3 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 {% if fixed_boundary %}; SET LR8 CR0 {% endif %};;
{% if fixed_boundary %}    INC LR8 128 ;;{% endif %}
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
{% if in0_d3 > 128 %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% endif %}
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ;;
{% for kx in range(kw) %}
{% if padding %}
    BLT.S LR6 CR0 skip_{{b}}_{{kx}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}}_{{kx}} ;;
    BLT.S LR7 CR0 skip_{{b}}_{{kx}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}}_{{kx}} ;;
{% endif %}
    SET LR9 LR4 ; SET LR15 LR7 {% if not fixed_boundary %}; SET LR8 CR0 {% endif %};;
{% if chunks > 1 %}
{% if fixed_boundary %}
    BLT.S LR15 LR8 lane_{{b}}_{{kx}} ;;
{% else %}
    SET LR0 CR0 ;; INC LR0 128 ;;
    BLT.S LR15 LR0 lane_{{b}}_{{kx}} ;;
{% endif %}
    DEC LR15 128 ; INC LR9 1 ;;
lane_{{b}}_{{kx}}:
{% if not fixed_boundary %}    SET LR0 CR0 ;;{% endif %}
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
{% if in0_d1 <= 3 %}
{% for c in range(in0_d1) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% for digit in range(3 if in0_d3 > 128 else 2) %}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 {% if digit == 0 and in0_d3 > 128 %}; ADD LR9 LR9 {{ cr.offsets }} ;;{% elif digit == 0 %}; {{ offset('LR9', in0_d2 * chunks) }}{% else %};;{% endif %}
{% endfor %}
{% endfor %}
{% else %}
ic_{{b}}_{{kx}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 {% if in0_d3 > 128 %}; ADD LR9 LR9 {{ cr.offsets }} ;;{% else %}; {{ offset('LR9', in0_d2 * chunks) }}{% endif %}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 {% if in0_d3 <= 128 %}; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{kx}} {% endif %};;
{% if in0_d3 > 128 %}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{kx}} ;;
{% endif %}
{% endif %}
{% if padding %}
    B tap_end_{{b}}_{{kx}} ;;
skip_{{b}}_{{kx}}:
    {{ offset('LR5', (3 if in0_d3 > 128 else 2) * in0_d1) }}
tap_end_{{b}}_{{kx}}:
{% endif %}
    INC LR7 1 ;;
{% endfor %}
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', chunks) }}
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    {{ offset('LR1', (out0_d2 - 1) * ob) }}
    INC LR10 1 ; {{ offset('LR3', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
    {{ rewind_output('generic', (out0_d2 * out0_d3 - 1) * ob) }}
    {{ offset('LR12', stride * chunks) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    HALT ;;
{% endif %}
