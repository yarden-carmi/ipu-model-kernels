{# Shared scalar address adjustment. #}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% if tokens %}
{# In NTC storage each accumulator lane is a token at a fixed channel.
   Seed a full tile with the folded bias and non-image tokens, then add
   each convolution dot product directly into its final lane. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set dot_chunks = (cin * pack + 127) // 128 %}
{% set horizontal = kw // pack %}
{% macro dot_loads(packed=false) %}
 {% for i in range(dot_chunks) %}
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR8 {{ cr.weights }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR3 {{ full }} ; LD.MULT R0 LR8 {{ cr.weights }} ; INC LR8 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR3 {{ full }} ; INC LR8 1 ; {% if packed %}ADD LR7 LR7 {{ cr.row_delta }}{% else %}INC LR7 1{% endif %} ;;
 {% endfor %}
{% endmacro %}
 INC LR13 127 ;;
token_channel:
 SET LR12 LR1 ; SET LR4 CR0 ; ADD LR1 LR1 {{ cr.panel_tail }}.L ;;
 DEC LR1 1 ;;
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
 {{ step('LR5', -padding) }}
 {{ step('LR14', -padding) }}
 {{ step('LR6', -padding * (pitch + dot_chunks)) }}
token_tile:
 SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR0 ; INC LR1 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR0 ; INC LR1 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
token_pixel:
 {% if prefix %}BEQ LR4 CR0 token_next ;;
 {% endif %}
 BGE.S LR4 {{ cr.yend }} token_next ;;
  {% if pack > 1 %}
  SET LR8 LR12 ; SET LR7 LR6 ;;
  LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
  {% for y in range(kh) %}
  LD.MULT R0 LR8 {{ cr.weights }} {% if not loop.last %}; ADD LR7 LR7 {{ cr.row_delta }}{% endif %} ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR3 {{ full }} ; LD.MULT R0 LR8 {{ cr.weights }} ; INC LR8 1 ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR3 {{ full }} ; INC LR8 1 {% if not loop.last %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0{% endif %} ;;
  {% endfor %}
 {% else %}
 SET LR8 LR12 ; SET LR10 CR0 ; SET LR11 LR6 ;;
token_ky:
 SET LR7 LR11 ; SET LR9 CR0 ;;
 {% if padding %}
 ADD LR15 LR14 LR10 ;;
 BLT.S LR15 CR0 token_skip_y ;;
 BGE.S LR15 {{ cr.input_hw }}.L token_skip_y ;;
 {% endif %}
 {% if horizontal > 1 %}DEC LR9 {{ horizontal - 1 }} ;;
 {% endif %}
 {% if padding %}SET LR15 LR5 ;;
 {% endif %}
 {% if horizontal > 1 %}token_kx:{% endif %}
 {% if padding %}
 BLT.S LR15 CR0 token_skip_x ;;
 BGE.S LR15 {{ cr.input_hw }}.H token_skip_x ;;
 {% endif %}
 {{ dot_loads() }}
 {% if padding %} B token_next_x ;;
token_skip_x:
 INC LR7 {{ dot_chunks }} ; INC LR8 {{ 2 * dot_chunks }} ;;
token_next_x:
 {% endif %}
 {% if horizontal > 1 %}
 INC LR9 1 {% if padding %}; INC LR15 1{% endif %} ; BLT.S LR9 CR0 token_kx ;;
 {% endif %}
 {% if padding %} B token_next_y ;;
token_skip_y:
 {{ step('LR8', 2 * dot_chunks * horizontal) }}
token_next_y:
 {% endif %}
 INC LR10 1 ; ADD LR11 LR11 {{ cr.row_delta }} ; BLT.S LR10 {{ cr.panel_tail }}.H token_ky ;;
 {% endif %}
 {{ step('LR6', stride * dot_chunks // pack) }}
 INC LR5 {{ stride }} ; BLT.S LR5 {{ cr.xend }} token_next ;;
 SET LR5 CR0 ; INC LR14 {{ stride }} ;;
 {{ step('LR5', -padding) }}
 {{ step('LR6', stride * pitch - ow * stride * dot_chunks // pack) }}
token_next:
 INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR13 token_pixel ;;
 BGE.S LR4 {{ cr.kernel_last }} token_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 INC LR2 1 ; B token_tile ;;
token_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 INC LR2 1 ; INC LR1 1 ;;
 BLT.S LR2 {{ cr.blocks }} token_channel ;;
 HALT ;;
{% else %}
{% set tap_cols = kw // pack %}
{% set x_step = stride * chunks // pack %}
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
    {{ pair(3,2,2,0,true,0) }}
    {{ pair(4,0,2,2,false,1) }}
    {{ pair(5,1,1,1,false,0,true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR9 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.xend }} packed_x ;;
    INC LR3 2 ; INC LR4 2 ; INC LR5 2 ; BLT.S LR9 {{ cr.panel_tail }} packed_y ;;
    HALT ;;
{% endif %}

{# Stream both weight digits while keeping the input chunk in R0.
   The lookahead after the last residual can read the zero sentinel. #}
{% macro channel(high) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if high %}; INC LR11 1{% else %}; BLT.S LR11 LR10 channels{% endif %} ;;
{% endmacro %}

{% macro store(mask) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
{% endmacro %}

{% if fork %}
outer_setup:
 INC LR12 2 ;;
{% endif %}
 {{ step('LR0', -padding) }}
 {{ step('LR1', -padding * (in0_d3 + 1) * chunks) }}
 oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
 ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
 {% if fork %}{{ step('LR4', 2 + 8 * cout) }}{% endif %}
 block:
 {% if fork %}INC LR4 1 ;{% endif %} LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
 ky:
 SET LR6 CR0 ; SET LR9 LR14 {% if padding %}; ADD LR7 LR0 LR5{% endif %} ;;
 {% if padding %}
 BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;
 {% endif %}
 kx:
 {% if padding %}
 ADD LR8 LR2 LR6 {% if chunks > 1 %}; SET LR7 CR0{% endif %} ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 {% endif %}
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
 channels:
 {{ channel(true) }}
 {{ channel(false) }}
{% if chunks > 1 %}
 DEC LR7 1 ; INC LR9 1 ; BNE LR7 CR1 chunk ;;
{% endif %}
 {% if padding and tap_cols > 1 %}next:{% endif %}
 {% if fork %}
 INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR12 kx ;;
 {% else %}
 {% if tap_cols > 1 %}INC LR6 1 {% if chunks == 1 %}; INC LR9 1{% endif %} ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;{% endif %}
 {% endif %}
 {% if padding %}next_row:{% endif %}
 {% if fork %}
 INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 LR12 ky ;;
 {% else %}
 {% if kh > 1 %}
 {% if chunks == 1 %}
 INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% else %}
 {{ step('LR14', in0_d3 * chunks) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% endif %}
 {% endif %}
 {% endif %}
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
 {% if x_step > 255 %}{{ step('LR1', x_step - 255) }}{% endif %}
 INC LR1 {{ [x_step, 255] | min }} ; INC LR2 {{ stride }} ;;
 {% if fork %}
 BLT.S LR2 {{ cr.xend }} ox ;;
 INC LR0 1 ;;
 ADD LR8 LR0 CR1 ;;
 BLT.S LR8 {{ cr.input_hw }}.L oy ;;
 {% else %}
 BLT.S LR2 {{ cr.xend }} ox ;;
 ADD LR1 LR1 {{ cr.row_delta }} ; INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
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
