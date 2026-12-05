{# Shared scalar address adjustment. #}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% if fork %}
{# Each cyclic window joins two pixels without sharing their NX8 scales.
   Border panels pair only the taps that remain on that side. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set wide = cin == 64 %}
{% set block = 32 if wide else 16 %}
{% set unroll = block if cout % block == 0 else (8 if cout % 8 == 0 else 1) %}
{% set borders = wide and in0_d2 > 1 and in0_d3 > 1 %}
{% macro dots(tag,next_y,digits,count) %}
dots_{{ tag }}:
    {% for i in range(count) %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if digits == 1 and loop.last %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR13 dots_{{ tag }}{% endif %} ;;
    {% if digits == 2 %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if loop.last %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR13 dots_{{ tag }}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{% macro pair(tag,ax,by,bx,next_y,scaled=false,edge=false,count=unroll,guard=false) %}
    {% if edge %}
    BEQ LR2 {{ edge }} skip_pair_{{ tag }} ;;
    {% endif %}
    INC LR6 {{ax}} ; SET LR8 LR{{3+by}} ; SET LR7 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.row_delta }} LR15 {% if guard %}; BEQ LR0 LR12 border_bottom {% endif %} ;;
    INC LR8 {{bx}} ; DEC LR7 1 ; LD.MULT.CYCLIC LR8 {{ cr.yend if scaled else cr.row_delta }} LR10 ;;
    {{ dots(tag,next_y,1 if wide else 2,count) }}
    {% if edge %}after_pair_{{ tag }}:{% endif %}
{% endmacro %}
{% macro border(tag, taps, index) %}
border_{{tag}}:
    {% if index < 3 %}
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ;;
    {% endif %}
    {{ step('LR1', (5 + 3*index)*cout) }}
    LD.MULT R0 LR1 {{ cr.weights }} ; SET LR6 LR{{ 3+taps[0][0] }} ;;
    {% for i in range(3) %}
    {% set a = taps[2*i] %}{% set b = taps[2*i+1] %}
    {{ pair(tag ~ '_' ~ i,a[1],b[0],b[1],taps[2*i+2][0] if i < 2 else 0,count=2 if cout % 2 == 0 else 1) }}
    {% endfor %}
    B packed_store ;;
{% endmacro %}
{% macro skip_pair(tag,next_y) %}
skip_pair_{{ tag }}:
    INC LR1 {{ cout if wide else 2 * cout }} ; SET LR6 LR{{3+next_y}} ; LD.MULT R0 LR1 {{ cr.weights }} ; B after_pair_{{ tag }} ;;
{% endmacro %}
    INC LR10 128 ; INC LR11 64 ; INC LR14 2 {% if wide %}; BNE {{ cr.qf_in0 }}.L {{ cr.full }}.H outer_setup{% endif %} ;;
    SET LR0 {{ cr.input_hw }}.H ; SET LR6 {{ cr.kernel_last }} ;;
    INC LR0 2 ;;
    SUB LR6 LR6 LR0 ;;
    MULT.VE LR15 CR0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; DEC LR8 1 ;;
    DEC LR6 1 ; SET LR2 {{ cr.input_hw }}.H ;;
zero_top_bottom:
    INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR8 ;;
    INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR6 ; BLT.S LR8 LR2 zero_top_bottom ;;
    SET LR8 CR0 ; SET LR6 LR0 ;;
    DEC LR8 1 ; DEC LR6 1 ; SET LR2 CR0 ;;
    SET LR12 {{ cr.input_hw }}.L ;;
    DEC LR12 1 ;;
zero_sides:
    ADD LR8 LR8 LR0 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR8 ;;
    ADD LR6 LR6 LR0 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR6 ; BLT.S LR2 LR12 zero_sides ;;
    SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR12 {{ cr.input_hw }}.H ;;
    INC LR12 2 ;;
pack_y:
    SET LR2 CR0 ;;
pack_x:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR2 1 ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR14 ; INC LR12 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR12 ;;
    {% if wide %}
    MULT.VE LR15 {{ cr.blocks }} 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR12 ; BLT.S LR2 {{ cr.input_hw }}.H pack_x ;;
    {% else %}
    BLT.S LR2 {{ cr.input_hw }}.H pack_x ;;
    {% endif %}
    INC LR6 1 ; INC LR12 2 ;;
    BLT.S LR6 {{ cr.input_hw }}.L pack_y ;;
    SET LR2 CR0 ;;
    SET LR14 {{ cr.input_hw }}.H ;;
    INC LR14 2 ;;
    SET LR3 CR0 ; SET LR4 LR14 ;;
    ADD LR5 LR14 LR14 ;;
    {% if cout >= 2 %} INC LR13 {{ cout - 2 }} ;; {% else %} DEC LR13 1 ;; {% endif %}
    SET LR0 CR0 ; SET LR12 {{ cr.input_hw }}.L ;;
    DEC LR12 1 ; DEC LR9 1 ;;
packed_y:
    SET LR2 CR0 ;;
packed_x:
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 {% if borders %}; BEQ LR2 CR0 border_left{% endif %} ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 {% if borders %}; BEQ LR2 {{ cr.xend }} border_right{% endif %} ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ; SET LR6 LR3 ; LD.MULT R0 LR1 {{ cr.weights }} {% if borders %}; BEQ LR0 CR0 border_top{% endif %} ;;
    {{ pair(1,0,2,0,0,edge=false if borders else 'CR0',guard=borders) }}
    {{ pair(2,2,2,2,1,edge=false if borders else cr.xend) }}
    {{ pair(3,0,1,2,0) }}
    {{ pair(4,1,2,1,1) }}
    {{ pair(5,1,1,1,0,wide) }}
packed_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; INC LR3 1 ; INC LR4 1 ;;
    INC LR5 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.xend }} packed_x ;;
    INC LR3 2 ; INC LR4 2 ; INC LR5 2 ;;
    INC LR0 1 ; BLT.S LR0 LR12 packed_y ;;
    HALT ;;
    {% if borders %}
    {{ border('left', [(0,1),(0,2),(1,1),(1,2),(2,1),(2,2)], 0) }}
    {{ border('right', [(0,0),(0,1),(1,0),(1,1),(2,0),(2,1)], 1) }}
    {{ border('top', [(1,0),(1,2),(2,0),(2,2),(1,1),(2,1)], 2) }}
    {{ border('bottom', [(1,0),(1,2),(0,0),(0,2),(1,1),(0,1)], 3) }}
    {% else %}
    {{ skip_pair(1,0) }}
    {{ skip_pair(2,1) }}
    {% endif %}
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
{% if not fork and chunks == 1 and kh == 3 and kw == 3 and stride == 1 and padding == 1 and cout <= 128 %}
{# Specialize the tap walk without changing the two-digit arithmetic.
   LR9 is the left-hand tap address, LR14 the current tap address. #}
{% macro direct_row(y) %}
    {% set panel_words = 32 * ((cin + 15) // 16) %}
    {% if y == 0 %}
    BEQ LR0 CR0 direct_skip_row_{{ y }} ;;
    {% elif y == 2 %}
    BEQ LR0 LR12 direct_skip_row_{{ y }} ;;
    {% endif %}
    SET LR14 LR9 ;;
    {% for x in range(3) %}
    {% if x != 1 %}
    BEQ LR2 {{ 'CR0' if x == 0 else 'LR8' }} direct_skip_{{ y }}_{{ x }} ;;
    {% endif %}
    LD.MULT R0 LR14 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
    LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR14 1 ;;
direct_channels_{{ y }}_{{ x }}:
    MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR11 LR10 direct_channels_{{ y }}_{{ x }} ;;
    {% if cin % 16 %}{{ step('LR4', panel_words - 2 * cin) }}{% endif %}
    {% if x != 1 %}
direct_next_{{ y }}_{{ x }}:
    {% endif %}
    {% endfor %}
    {% if y < 2 %}ADD LR9 LR9 {{ cr.input_hw }}.H ;;{% endif %}
    {% if y < 2 %}direct_next_row_{{ y }}:{% endif %}
{% endmacro %}
    SET LR12 {{ cr.input_hw }}.L ; SET LR8 {{ cr.input_hw }}.H ; SET LR10 {{ cr.panel_tail }}.H ;;
    DEC LR12 1 ; DEC LR8 1 ; DEC LR10 {{ 1 + (-cin % 16) }} ;;
    DEC LR13 1 ;;
    {{ step('LR1', -in0_d3 - 1) }}
direct_y:
    SET LR2 CR0 ;;
direct_x:
    SET LR4 CR0 ; SET LR9 LR1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    {% for y in range(3) %}{{ direct_row(y) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR8 direct_x ;;
    INC LR0 1 ; BLT.S LR0 LR12 direct_y ;;
    HALT ;;
    {% for y in range(3) %}
    {% for x in [0, 2] %}
direct_skip_{{ y }}_{{ x }}:
    ADD LR4 LR4 {{ cr.panel_tail }}.L ; INC LR14 1 ; B direct_next_{{ y }}_{{ x }} ;;
    {% endfor %}
    {% if y != 1 %}
direct_skip_row_{{ y }}:
    {% for x in range(3) %}ADD LR4 LR4 {{ cr.panel_tail }}.L {% if x == 2 %}{% if y == 0 %}; ADD LR9 LR9 {{ cr.input_hw }}.H {% endif %}; B {{ 'direct_next_row_0' if y == 0 else 'direct_next_2_2' }}{% endif %} ;;{% endfor %}
    {% endif %}
    {% endfor %}
{% else %}
 {{ step('LR0', -padding) }}
 {{ step('LR1', -padding * (in0_d3 + 1) * chunks) }}
 oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
 ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
 {% if fork %}{{ step('LR4', 2 + cout * (17 if borders else (5 if wide else 10))) }}{% endif %}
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
 {% if padding and kw > 1 %}next:{% endif %}
 {% if fork %}
 INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR12 kx ;;
 {% else %}
 {% if kw > 1 %}INC LR6 1 {% if chunks == 1 %}; INC LR9 1{% endif %} ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;{% endif %}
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
 {% if stride * chunks > 255 %}{{ step('LR1', stride * chunks - 255) }}{% endif %}
 INC LR1 {{ [stride * chunks, 255] | min }} ; INC LR2 {{ stride }} ;;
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
