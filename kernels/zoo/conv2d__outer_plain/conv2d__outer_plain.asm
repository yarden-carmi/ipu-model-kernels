{# Shared scalar address adjustment. #}
{% macro step(r,n) %}
{% for slab in range(0,n|abs,261120) %}
{% for tile in range(slab,[slab+261120,n|abs]|min,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endfor %}
{% endmacro %}
{# On these 3x3 paths, use the leading digit alone for selected channels.
   Keep the interleaved weight layout so the fallback still has both digits. #}
{% set sparse_residual = ((cin == 96 and padding == 1 or cin == 48 and padding == 0) and cout == 64 or cin == 256 and cout > 96 and padding == 1) and kh == 3 and kw == 3 and stride == 1 %}
{% set unroll_spatial = cin == 3 and cout <= 128 and padding == 0 and kh == 3 and kw == 3 and stride == 1 %}
{% set interior = cin == 3 and cout <= 128 and not unroll_spatial and 2 <= kw <= 8 and 2 <= kh <= 8 and in0_d2 >= kh and in0_d3 >= kw %}
{% if fork %}
{# Each cyclic window joins the upper copy of one pixel to the lower
   copy of another, keeping their independent NX8 scales. The reduced
   precision tap pair is only used with E1 inputs. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set unroll = 16 if cout % 16 == 0 else (8 if cout % 8 == 0 else 1) %}
{% macro dots(tag,split,next_y) %}
dots_{{ tag }}:
    {% for i in range(unroll) %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if not split and i + 1 == unroll %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR13 dots_{{ tag }}{% endif %} ;;
    {% if split %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if i + 1 == unroll %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR0 dots_{{ tag }}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{% macro pair(tag,ax,by,bx,split,next_y,scaled=false) %}
    INC LR6 {{ax}} ; SET LR8 LR{{3+by}} ; SET LR7 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.row_delta }} LR15 ;;
    INC LR8 {{bx}} ; DEC LR7 1 ; LD.MULT.CYCLIC LR8 {{ cr.yend if scaled else cr.row_delta }} LR10 ;;
    {{ dots(tag,split,next_y) }}
{% endmacro %}
    INC LR10 128 ; INC LR11 64 ; INC LR14 2 ; BNE {{ cr.qf_in0 }}.L {{ cr.full }}.H outer_setup ;;
    SET LR0 {{ cr.kernel_last }} ;;
    ADD LR0 LR0 {{ cr.kernel_last }} ;;
    MULT.VE LR15 CR0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; DEC LR8 1 ;;
zero_halo:
    INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR8 ; BLT.S LR8 LR0 zero_halo ;;
    SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR12 {{ cr.input_hw }}.H ;;
    INC LR12 2 ;;
pack_y:
    SET LR2 CR0 ;;
pack_x:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR2 1 ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR14 ; INC LR12 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR12 ;;
    MULT.VE LR15 {{ cr.blocks }} 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR12 ; BLT.S LR2 {{ cr.input_hw }}.H pack_x ;;
    INC LR6 1 ; INC LR12 2 ;;
    BLT.S LR6 {{ cr.input_hw }}.L pack_y ;;
    SET LR2 CR0 ;;
    SET LR14 {{ cr.input_hw }}.H ;;
    INC LR14 2 ;;
    SET LR3 CR0 ; SET LR4 LR14 ;;
    ADD LR5 LR14 LR14 ;;
    {% if cout >= 2 %} INC LR13 {{ cout - 2 }} ;; {% else %} DEC LR13 1 ;; {% endif %}
    SET LR0 LR13 ;;
    INC LR0 1 ;;
packed_y:
    SET LR2 CR0 ;;
packed_x:
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ; SET LR6 LR3 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    {{ pair(1,1,2,1,true,1) }}
    {{ pair(2,0,1,2,true,0) }}
    {{ pair(3,2,2,0,false,0) }}
    {{ pair(4,0,2,2,false,1) }}
    {{ pair(5,1,1,1,false,0,true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR9 1 ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.xend }} packed_x ;;
    INC LR3 2 ; INC LR4 2 ; INC LR5 2 ;;
    SET LR8 LR3 ;;
    {{ step('LR8', 2 * (in0_d3 + 2)) }}
    BLT.S LR8 {{ cr.kernel_last }} packed_y ;;
    HALT ;;
{% endif %}

{# Stream both weight digits while keeping the input chunk in R0.
   The lookahead after the last residual can read the zero sentinel. #}
{% macro channel(high, next_pixel=false) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if high %}; INC LR11 1{% else %}; BLT.S LR11 LR10 channels{% endif %}{% if next_pixel %} ; INC LR9 1{% endif %} ;;
{% endmacro %}

{% macro store(mask) %}
 ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.qf_out0 }}.L {{ cr.row_delta }} LR13 ;;
{% endmacro %}

{# The entire window is in bounds. Walk a row without per-tap branches,
   carrying the next coefficient across taps and skipping panel padding. #}
{% macro interior_rows() %}
 interior_ky:
 SET LR9 LR14 ; INC LR5 1 ;;
 {% for x in range(kw) %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H {% if x == 0 %}; ADD LR14 LR14 {{ cr.input_hw }}.H{% endif %} ;;
 {% for c in range(3) %}
 {{ channel(true, c == 0) }}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 {{ 27 if c == 2 else 1 }} ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if x == kw - 1 and c == 2 %}; BLT.S LR5 {{ cr.kernel_last }}.H interior_ky{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}

{% set valid_stream = not padding and stride == 1 and kh == 3 and kw == 3 and not dot and (cin == 3 or (cin % 128 == 0 and chunks <= 2)) %}
{% if valid_stream %}
{# Stream valid taps with both coefficient digits. Input and weight
   pointers stay live across the unrolled taps; only channels loop. #}
 SET LR12 {{ cr.blocks }} ; SET LR10 {{ cr.panel_tail }}.H ; SET LR8 {{ cr.xend }} ;;
 DEC LR12 1 ; DEC LR10 1 ; DEC LR8 1 ;;
 {{ step('LR7', 1 + (in0_d3 - 3) * chunks) }}
valid_y:
 SET LR2 CR0 ;;
valid_x:
 SET LR3 CR0 ; SET LR4 CR0 ;;
valid_block:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; SET LR9 LR1 ; SET LR6 LR13 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR4 1 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
 {% for tap in range(9) %}
 {% for chunk in range(chunks) %}
 {% if tap or chunk %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ; ADD LR14 LR9 {{ 'CR1' if tap % 3 != 2 or chunk != chunks - 1 else 'LR7' }} ;;
 {% else %}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR4 1 ; ADD LR14 LR9 CR1 ;;
 {% endif %}
 {% if cin == 3 %}
 {% for c in range(3) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 ; SET LR9 LR14 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 {{ 27 if loop.last else 1 }} ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% endfor %}
 {% else %}
valid_channels_{{tap}}_{{chunk}}:
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 ; SET LR9 LR14 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR11 LR10 valid_channels_{{tap}}_{{chunk}} ;;
 {% endif %}
 {% endfor %}
 {% endfor %}
 {% if cout > 128 %}BLT.S LR3 LR12 valid_full ;;{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR13 1 ; INC LR1 {{chunks}} ; INC LR2 1 ; BLT.S LR2 LR8 valid_x ;;
 ADD LR1 LR1 {{ cr.row_delta }} ; INC LR0 1 ;;
 BLT.S LR0 {{ cr.yend }} valid_y ;;
 HALT ;;
 {% if cout > 128 %}
valid_full:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR13 1 ; INC LR3 1 ; B valid_block ;;
 {% endif %}
{% else %}

{# Reduce the input chunks directly into one output lane. The next
   coefficient row is loaded alongside the current dot product. #}
{% macro dot_tap() %}
 {% set unroll = 8 if cout % 8 == 0 else 1 %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; DEC LR4 1 ; SET LR7 {{ cr.full }}.H ;;
 {% if chunks == 2 %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR10 ; INC LR9 1 ;;
 {% endif %}
 LD.MULT R0 LR4 {{ cr.weights }} ; INC LR4 1 ;;
 dot_channels:
 {% for c in range(unroll) %}
 {% for digit in range(dot_digits) %}
 MULT.RC.VV {{ 'LR11' if digit < 2 else 'LR10' }} R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L {% if digit == 0 %}; INC LR7 1{% endif %} ; LD.MULT R0 LR4 {{ cr.weights }} ; INC LR4 1 {% if loop.last and c == unroll - 1 %}; BLT.S LR7 LR12 dot_channels{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR9 1 ;;
{% endmacro %}

{% if fork %}
outer_setup:
 INC LR12 2 ;;
{% endif %}
 {% if dot %}
 INC LR10 128 ; INC LR12 {{ cout - 1 }} ;;
 {% endif %}
 {% if cout == 64 and out0_d2 <= 19 and not dot and not fork %}
 SET LR12 CR0 ;;
 {% endif %}
 {{ step('LR0', -padding) }}
  {{ step('LR1', -padding * (in0_d3 + 1) * chunks) }}
 oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
 ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
 {% if fork %}{{ step('LR4', 2 + 7 * cout) }}{% endif %}
 block:
 {% if fork %}INC LR4 1 ;{% endif %} LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 {% if unroll_spatial or interior %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15{% endif %} ;;
 {% if interior %}
 {% if padding %}
 SET LR7 LR0 ; SET LR8 LR2 ; BLT.S LR0 CR0 ky ;;
 INC LR7 {{ kh - 1 }} ; INC LR8 {{ kw - 1 }} ; BLT.S LR2 CR0 ky ;;
 BGE.S LR7 {{ cr.input_hw }}.L ky ;;
 BGE.S LR8 {{ cr.input_hw }}.H ky ;;
 {% endif %}
 DEC LR5 1 ;;
 {{ interior_rows() }}
 B finish_pixel ;;
 {% endif %}
 {% if not interior or padding %}
 {% for yy in range(3 if unroll_spatial else 1) %}{% if not unroll_spatial %}ky:{% endif %}
 SET LR6 CR0 ; SET LR9 LR14 {% if padding %}; ADD LR7 LR0 LR5{% endif %} ;;
 {% if padding %}
 BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;
 {% endif %}
 {% for xx in range(3 if unroll_spatial else 1) %}{% if not unroll_spatial %}kx:{% endif %}
 {% if padding %}
 ADD LR8 LR2 LR6 {% if chunks > 1 %}; SET LR7 CR0{% endif %} ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 {% endif %}
  {% if dot %}
  {{ dot_tap() }}
  {% elif unroll_spatial %}
  LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
  {% for i in range(3) %}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% if i < 2 %}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% else %}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 27 ; INC LR9 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% endif %}
  {% endfor %}
  {% else %}
 {% if chunks > 1 %}
 {% if not padding %}SET LR7 CR0 ;;{% endif %}
 INC LR7 {{ chunks }} ;;
 {% endif %}
 {% if chunks > 1 %}
 chunk:
 {% endif %}
{% if fork %}
 SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
 INC LR10 63 ; DEC LR11 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
{% elif chunks > 1 %}
 {% if in0_d1 % 128 != 0 %}
 SET LR10 {{ cr.panel_tail }}.H ; BEQ LR7 CR1 chunk_load ;;
 SET LR10 CR0 ;;
 INC LR10 128 ;;
 chunk_load:
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ; SET LR10 {{ cr.panel_tail }}.H ;;
 {% endif %}
 DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ; SET LR10 {{ cr.panel_tail }}.H ;;
 DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% endif %}
  {% if sparse_residual %}DEC LR10 1 ;;{% endif %}
 {% if not unroll_spatial %}channels:{% endif %}
   {% if sparse_residual %}
  {% for i in range(4) %}
   {% if i < 3 %}
  {{ channel(true) }}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% else %}
   MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 2 ; INC LR11 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if loop.last %}; BLT.S LR11 LR10 channels{% endif %} ;;
  {% endif %}
  {% endfor %}
  {% else %}
  {% if chunks == 1 and cin <= 3 %}
  {% for i in range(cin) %}
  {{ channel(true) }}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% endfor %}
  {% else %}
  {% if chunks == 1 and cin % 4 == 0 %}
  {% for i in range(3) %}
  {{ channel(true) }}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% endfor %}
  {% endif %}
  {{ channel(true) }}
  {{ channel(false) }}
  {% endif %}
  {% endif %}
{% if chunks > 1 %}
 DEC LR7 1 ; INC LR9 1 ; BNE LR7 CR1 chunk ;;
 {% endif %}
 {% endif %}
  {% if not dot and not fork and cin % 16 and not unroll_spatial %}
 {{ step('LR4', 2 * (16 - cin % 16)) }}
 {% endif %}
 {% if padding and kw > 1 %}next:{% endif %}
 {% if fork %}
 INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR12 kx ;;
 {% else %}
  {% if unroll_spatial %}{% else %}
  {% if kw > 1 %}INC LR6 1 {% if chunks == 1 and not dot %}; INC LR9 1{% endif %} ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;{% endif %}
  {% endif %}
 {% endif %}
 {% endfor %}
 {% if padding %}next_row:{% endif %}
 {% if fork %}
 INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 LR12 ky ;;
 {% else %}
  {% if unroll_spatial %}{% if yy < 2 %}ADD LR14 LR14 {{ cr.input_hw }}.H ;;{% endif %}{% else %}
  {% if kh > 1 %}
 {% if chunks == 1 %}
 INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% else %}
  {{ step('LR14', in0_d3 * chunks) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
  {% endif %}
  {% endif %}
  {% endif %}
  {% endif %}
 {% endfor %}
 {% endif %}
 {% if interior %}finish_pixel:{% endif %}
 {% if not fork %}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 {% endif %}
 {{ store(cr.tail ~ '.L') }}
 INC LR13 1 ; B advance ;;
 {% if not fork %}
 fullstore:
 {{ store(cr.full ~ '.L') }}
 INC LR13 1 ; B block ;;
 {% endif %}
 advance:
  {% set xstep = stride * chunks %}
  {% if xstep > 255 %}{{ step('LR1', xstep - 255) }}{% endif %}
  INC LR1 {{ [xstep, 255] | min }} ; INC LR2 {{ stride }} ;;
 {% if fork %}
  BLT.S LR2 {{ cr.xend }} ox ;;
  INC LR0 1 ;;
 ADD LR8 LR0 CR1 ;;
 BLT.S LR8 {{ cr.input_hw }}.L oy ;;
 {% else %}
  BLT.S LR2 {{ cr.xend }} ox ;;
  {{ step('LR1', chunks * stride * (in0_d3 - out0_d3)) }}
  INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 {% endif %}
  {% if false %}
  {# Repack pixel-major channel vectors into columns of six height vectors. #}
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
  SET LR12 CR0 ; SET LR14 CR0 ; SET LR8 CR0 ;;
  SET LR15 CR0 ;;
  {{ step('LR12', cout) }}
  {{ step('LR14', out0_d2) }}
repack_x:
  SET LR5 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
repack_group:
  MULT.EE LR0 CR0 0 LR15 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ; SET LR11 CR0 ;;
  DEC LR7 1 ;;
repack_channel:
  ADD LR4 LR9 LR6 ; SET LR3 CR0 ; SET LR8 CR0 ;;
  INC LR5 1 ; INC LR10 1 ; INC LR11 1 ;;
  INC LR8 128 ;;
  BLT.S LR5 LR8 repack_no_wrap ;;
  SET LR5 CR0 ; INC LR6 1 ;;
repack_no_wrap:
  SET LR8 CR0 ;;
  {% if out0_d2 * 6 <= 128 %}
  BGE.S LR10 LR12 repack_store ;;
  INC LR8 6 ;;
  BLT.S LR11 LR8 repack_channel ;;
repack_store:
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
  INC LR1 1 ;;
  SET LR8 CR0 ; BLT.S LR10 LR12 repack_group ;;
  {% endif %}
  {{ step('LR9', (cout + 127) // 128) }}
  INC LR0 1 ; SET LR8 CR0 ;;
  {{ step('LR8', out0_d3) }}
  BLT.S LR0 LR8 repack_x ;;
  {% endif %}
  {# Legacy transpose paths are not used by the packed-height output. #}
  {% if true %}
  {% if false %}
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
  SET LR8 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
  SET LR11 CR0 ;;
  INC LR8 {{ out0_d2 - 1 }} ; INC LR7 3 ; INC LR11 64 ;;
transpose_y:
  SET LR2 CR0 ;;
transpose_group:
  MULT.EE LR2 CR0 0 LR15 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR2 ; SET LR6 CR0 ; SET LR10 CR0 ;;
  DEC LR6 1 ;;
transpose_channel:
  SET LR4 LR9 ; SET LR3 CR0 ;;
  INC LR5 1 ; INC LR10 1 ; BLT.S LR10 LR7 transpose_channel ;;
  ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR2 4 ;;
  INC LR1 1 ; BLT.S LR2 LR11 transpose_group ;;
  {{ step('LR9', out0_d3) }}
  INC LR0 1 ; BLT.S LR0 LR8 transpose_y ;;
  {% else %}
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 {% if cout == 32 %}SET LR8 CR0 ;; INC LR8 4 ;;{% endif %}
 {% if cout == 32 %}
 SET LR10 CR0 ; SET LR11 CR0 ;;
 {% for bit in range(30, -1, -1) %}
 ADD LR10 LR10 LR10 ; ADD LR11 LR11 LR11 ;;
 {% if (0x03020100 // (2 ** bit)) % 2 %}INC LR10 1 ;;{% endif %}
 {% if (0x07060504 // (2 ** bit)) % 2 %}INC LR11 1 ;;{% endif %}
 {% endfor %}
 {% endif %}
 {{ step('LR6', out0_d2) }} {{ step('LR7', out0_d3) }}
pack_x_out:
 SET LR4 LR0 ; SET LR5 CR0 ;;
 {% if cout == 32 %}SET LR12 LR10 ; SET LR13 LR11 ;;{% endif %}
pack_y_out:
 {% if cout == 32 %}
  LD.MULT.CYCLIC LR4 {{ cr.row_delta }} LR3 ;;
  {% for k in range(4) %}
  MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if k %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% endif %} ;;
  {% endfor %}
  SET LR10 CR0 ; SET LR11 CR0 ;;
  {% for bit in range(30, -1, -1) %}
  ADD LR10 LR10 LR10 ; ADD LR11 LR11 LR11 ;;
  {% if (0x03020100 // (2 ** bit)) % 2 %}INC LR10 1 ;;{% endif %}
  {% if (0x07060504 // (2 ** bit)) % 2 %}INC LR11 1 ;;{% endif %}
  {% endfor %}
  ADDBI LRD12 8 ; INC LR5 1 ;;
  {{ step('LR4', out0_d3) }}
  INC LR2 1 ;;
  BGE.S LR2 LR8 pack_store_32 ;;
  BLT.S LR5 LR6 pack_y_out ;;
  ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;; INC LR1 1 ; B pack_next_32 ;;
 pack_store_32:
  ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ; SET LR12 LR10 ;; INC LR1 1 ;;
  SET LR13 LR11 ; BLT.S LR5 LR6 pack_y_out ;;
 pack_next_32:
  SET LR2 CR0 ; INC LR0 1 ;; BLT.S LR0 LR7 pack_x_out ;;
 {% else %}
 LD.MULT.CYCLIC LR4 {{ cr.row_delta }} LR3 ;;
 MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR3 ; INC LR5 1 ;;
 {{ step('LR4', out0_d3) }}
 {% if out0_d2 % 2 %}
 BGE.S LR5 LR6 pack_last_out ;;
 {% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.row_delta }} LR3 ;;
 INC LR2 2 ;;
 MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR2 ; INC LR5 1 ;;
 {{ step('LR4', out0_d3) }}
 SET LR2 CR0 ;;
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; BLT.S LR5 LR6 pack_y_out ;;
 {% if out0_d2 % 2 %}B pack_next_x ;;
pack_last_out:
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
pack_next_x:{% endif %}
 INC LR0 1 ;;
  BLT.S LR0 LR7 pack_x_out ;;
 {% endif %}
  {% endif %}
  {% endif %}
 HALT ;;
 {% if padding %}
 skip:
 {% if fork %}INC LR4 128 ; B next ;;{% else %}ADD LR4 LR4 {{ cr.panel_tail }}.L {% if chunks > 1 %}; INC LR9 {{ chunks }}{% endif %} ; B {{ 'next' if kw > 1 else 'next_row' }} ;;{% endif %}
 skip_row:
 {% if fork %}{{ step('LR4', 384) }}{% else %}{% for x in range(kw) %} ADD LR4 LR4 {{ cr.panel_tail }}.L ;; {% endfor %}{% endif %}
 B next_row ;;
 {% endif %}
{% endif %}
