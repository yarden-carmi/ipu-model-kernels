{# Shared scalar address adjustment. #}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% set pack = 2 if cout <= 64 else 1 %}
{% set ipack = 2 %}
{% set irows = (in0_d3 * ipack + 127) // 128 %}
{% set single = cin == 192 and cout == 64 and kh == 3 and kw == 3 %}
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
{% macro channel(high,branch=true) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if high %}; INC LR11 1{% elif branch %}; BLT.S LR11 LR10 channels{% endif %} ;;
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
 {% if pack > 1 %}SET LR12 CR0 ;;{% endif %}
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
 ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
 {% if pack > 1 %}
 BEQ LR12 CR0 first_slot ;;
 {{ step('LR4', (1 + kh * kw * (panel // 2)) if single else (2 + kh * kw * panel)) }}
 first_slot:
 SET LR3 CR0 ;;
 {% endif %}
 {% if fork %}{{ step('LR4', 2 + 8 * cout) }}{% endif %}
 block:
 {% if fork %}INC LR4 1 ;{% endif %} LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% if not bias %}
 {% if pack > 1 %}
 BNE LR12 CR0 zero_add ;;
 {% endif %}
 MULT.RC.VE LR15 CR0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 {{ 1 if single else 2 }} ;;
 {% if pack > 1 %}
 B zero_done ;;
 zero_add:
 MULT.RC.VE LR15 CR0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 {{ 1 if single else 2 }} ;;
 zero_done:
 SET LR5 CR0 ;;
 {% endif %}
 {% else %}
 {% if pack > 1 %}
 BNE LR12 CR0 bias_add ;;
 {% endif %}
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% if pack > 1 %}
 B bias_done ;;
 bias_add:
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 bias_done:
 {% endif %}
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
 {% endif %}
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
 ADD LR8 LR0 LR5 ; ADD LR11 LR2 LR6 ; SET LR9 CR0 ;;
 SET LR10 CR0 ;;
 {% if in0_d2 >= 32 and irows * 16 <= 255 %}
 SET LR7 CR0 ;; INC LR7 32 ;;
 input_divide_fast:
 BLT.S LR8 LR7 input_divide ;;
 DEC LR8 32 ; INC LR9 {{ 16 * irows }} ; B input_divide_fast ;;
 {% endif %}
 input_divide:
 SET LR7 CR0 ;; INC LR7 2 ;;
 BLT.S LR8 LR7 input_remainder ;;
 DEC LR8 2 ; INC LR9 {{ irows }} ; B input_divide ;;
 input_remainder:
 BEQ LR8 CR0 input_lane ;;
 {% if in0_d3 <= 255 %}INC LR11 {{ in0_d3 }} ;;{% else %}ADD LR11 LR11 {{ cr.input_hw }}.H ;;{% endif %}
 DEC LR8 1 ; B input_remainder ;;
 input_lane:
 SET LR7 CR0 ;; INC LR7 128 ;;
 BLT.S LR11 LR7 input_load ;;
 DEC LR11 128 ; INC LR9 1 ; B input_lane ;;
 input_load:
 LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% if cin > 1 %}
 SET LR7 CR0 ;; {{ step('LR7', cin - 1) }}
  channels:
 {% if single %}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; ADD LR9 LR9 {{ cr.row_delta }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR10 1 ;;
  LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR10 LR7 channels ;;
 {% else %}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; ADD LR9 LR9 {{ cr.row_delta }} ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR10 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
  LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR10 LR7 channels ;;
 {% endif %}
 {% endif %}
 {% if not single %}MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;{% endif %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
 {% if cin % 16 %}INC LR4 {{2 * (16 - cin % 16)}} ;;{% endif %}
 {% if padding and kw > 1 %}next:{% endif %}
 {% if fork %}
 INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR12 kx ;;
 {% else %}
 {% if kw > 1 %}{{ step('LR9', chunks - (chunks if chunks > 1 else 0)) }} INC LR6 1 ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;{% endif %}
 {% endif %}
 {% if padding %}next_row:{% endif %}
 {% if fork %}
 INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 LR12 ky ;;
 {% else %}
 {% if kh > 1 %}
 {{ step('LR14', in0_d3 * chunks) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% endif %}
 {% endif %}
 {% if not fork and pack == 1 %}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 {% endif %}
 {% if pack > 1 %}
 BNE LR12 CR0 packed_store ;;
 INC LR12 1 ;;
 SET LR8 LR2 ;;
 INC LR8 {{ stride }} ;;
 BGE.S LR8 {{ cr.xend }} packed_store ;;
 B advance ;;
 packed_store:
 {{ store(cr.full ~ '.L') }}
 SET LR12 CR0 ; INC LR13 1 ; B advance ;;
 {% else %}
 {{ store(cr.tail ~ '.L') }}
 INC LR13 1 ; B advance ;;
 {% if not fork %}
 fullstore:
 {{ store(cr.full ~ '.L') }}
 INC LR13 1 ; B block ;;
 {% endif %}
 {% endif %}
  advance:
 {% if stride * chunks > 255 %}{{ step('LR1', stride * chunks - 255) }}{% endif %}
 INC LR1 {{ [stride * chunks, 255] | min }} ; INC LR2 {{ stride }} ;;
 {% if fork %}
  BLT.S LR2 {{ cr.xend }} ox ;;
 INC LR0 1 ;;
 ADD LR8 LR0 CR1 ;;
 BLT.S LR8 {{ cr.input_hw }}.L oy ;;
  {% else %}
   BLT.S LR2 {{ cr.xend }} ox ;;
 {% if kh == 1 and kw == 1 and padding == 0 %}
 {{ step('LR1', stride * (in0_d3 - out0_d3) * chunks) }}
 {% endif %}
   INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 {% endif %}
 HALT ;;
 {% if padding %}
 skip:
 {% if fork %}INC LR4 128 ; B next ;;{% elif single %}{{ step('LR4', panel // 2) }} B {{ 'next' if kw > 1 else 'next_row' }} ;;{% else %}ADD LR4 LR4 {{ cr.panel_tail }}.L {% if chunks > 1 %}; INC LR9 {{ chunks }}{% endif %} ; B {{ 'next' if kw > 1 else 'next_row' }} ;;{% endif %}
 skip_row:
 {% if fork %}{{ step('LR4', 384) }}{% elif single %}{{ step('LR4', kw * panel // 2) }}{% else %}{% for x in range(kw) %} ADD LR4 LR4 {{ cr.panel_tail }}.L ;; {% endfor %}{% endif %}
 B next_row ;;
 {% endif %}
