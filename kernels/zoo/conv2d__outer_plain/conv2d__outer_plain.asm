{% if not fork and cin == 64 %}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
 {{ step('LR0', -padding) }}
 {{ step('LR1', -padding * (w + 1)) }}
oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
ox:
{% if kh == 3 and kw == 3 and padding == 1 and stride == 1 and cout <= 128 and w <= 257 %}
 BLT.S LR0 CR0 slow ;;
 BLT.S LR2 CR0 slow ;;
 SET LR7 {{ cr.input_hw }}.L ;;
 DEC LR7 2 ;;
 BGE.S LR0 LR7 slow ;;
 SET LR7 {{ cr.input_hw }}.H ;;
 DEC LR7 2 ;;
 BGE.S LR2 LR7 slow ;;
 SET LR4 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
 SET LR9 LR1 ; SET LR7 CR0 ;;
 LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR7 61 ;;
 {% for y in range(3) %}
 {% for x in range(3) %}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; SET LR11 CR0 ;;
 DEC LR11 1 ;;
fast_channel_{{y}}_{{x}}:
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR4 1 ; INC LR11 1 ; BLT.S LR11 LR7 fast_channel_{{y}}_{{x}} ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; INC LR4 1 {% if not (y == 2 and x == 2) %}; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 {{ 1 if x < 2 else w - 2 }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B advance ;;
slow:
{% endif %}
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ;;
ky:
 ADD LR7 LR0 LR5 ;;
 BLT.S LR7 CR0 skiprow ;;
 BGE.S LR7 {{ cr.input_hw }}.L skiprow ;;
 SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR7 {{ kw }} ;;
kx:
 ADD LR8 LR2 LR6 ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 ADD LR9 LR14 LR6 ; SET LR10 {{ cr.panel_tail }}.L ; SET LR11 CR0 ;;
 LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 1 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
{% macro channel64(last) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not last %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15{% endif %} ; INC LR4 1 ; INC LR11 1 ;;
{% endmacro %}
{% for half in range(2) %}
{% for i in range(32) %}
 {{ channel64(half == 1 and i == 31) }}
{% endfor %}
{% endfor %}
next:
 INC LR6 1 ;;
 BLT.S LR6 LR7 kx ;;
kyadvance:
 INC LR5 1 ; SET LR7 CR0 ;;
 {{ step('LR14', w) }}
 INC LR7 {{ kh }} ;;
 BLT.S LR5 LR7 ky ;;
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B advance ;;
fullstore:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B block ;;
advance:
 INC LR1 {{ stride }} ; INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.xend }} ox ;;
 {{ step('LR1', stride * (w - out0_d3)) }}
 INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
  skip:
 ADD LR4 LR4 {{ cr.panel_tail }}.L ; B next ;;
skiprow:
 {{ step('LR4', kw * panel) }}
 B kyadvance ;;
{% elif fork %}
{# Each cyclic window joins the upper copy of one pixel to the lower
   copy of another, keeping their independent NX8 scales. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set special = cin == 64 and cout == 64 and w >= 3 %}
{% set unroll = 1 if special else (32 if cout % 32 == 0 else (16 if cout % 16 == 0 else (8 if cout % 8 == 0 else 1))) %}
{% macro dots(tag,split,next_y) %}
dots_{{ tag }}:
    {% for group in range(2 if not special and not split and cout == 64 else 1) %}
    {% for i in range(unroll) %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if not split and i + 1 == unroll and (cout != 64 or group == 1) %}; SET LR6 LR{{3+next_y}} {% if cout != 64 %}; BLT.S LR7 LR13 dots_{{ tag }}{% endif %}{% endif %} ;;
    {% if split %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if i + 1 == unroll %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR0 dots_{{ tag }}{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro pair(tag,ax,by,bx,split,next_y,scaled=false) %}
    INC LR6 {{ax}} ; SET LR8 LR{{3+by}} ; SET LR7 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.row_delta }} LR15 ;;
    INC LR8 {{bx}} ; DEC LR7 1 ; LD.MULT.CYCLIC LR8 {{ cr.yend if scaled else cr.row_delta }} LR10 ;;
    {{ dots(tag,split,next_y) }}
{% endmacro %}
    INC LR10 128 ; INC LR11 64 ; INC LR14 2 ;;
    SET LR0 {{ cr.kernel_last }} ;;
    ADD LR0 LR0 {{ cr.kernel_last }} ;;
{% if special %}
    SET LR6 CR0 ; INC LR7 255 ;;
    INC LR7 25 ;;
    BEQ LR7 {{ qi }} skip_halo ;;
{% endif %}
    MULT.VE LR15 CR0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; DEC LR8 1 ;;
zero_halo:
    INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR8 ; BLT.S LR8 LR0 zero_halo ;;
{% if special %}skip_halo:{% endif %}
    SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR12 {{ cr.input_hw }}.H ;;
    INC LR12 2 ;;
pack_y:
    SET LR2 CR0 ;;
{% if special %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
pack_x:
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR2 1 ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR14 ; INC LR12 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR12 ; BEQ LR2 {{ cr.input_hw }}.H pack_last ;;
    MULT.VE LR15 {{ cr.blocks }} 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR12 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; B pack_x ;;
pack_last:
    MULT.VE LR15 {{ cr.blocks }} 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR12 ; INC LR8 1 ;;
{% else %}
pack_x:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR2 1 ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR14 ; INC LR12 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR12 ;;
    MULT.VE LR15 {{ cr.blocks }} 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR12 ; BLT.S LR2 {{ cr.input_hw }}.H pack_x ;;
{% endif %}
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
{% macro pixels(wide) %}
oy_{{wide}}:
    SET LR2 CR0 ;;
ox_{{wide}}:
    SET LR1 LR12 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ; SET LR6 LR3 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    {{ pair('1_'~wide,1,2,1,wide,1) }}
    {{ pair('2_'~wide,0,1,2,wide,0) }}
    {{ pair('3_'~wide,2,2,0,wide,0) }}
    {{ pair('4_'~wide,0,2,2,wide,1) }}
    {{ pair('5_'~wide,1,1,1,wide,0,not wide) }}
{% if not wide %}
    # Recover the scaled sum as two NX8 digits before undoing the channel scale.
    SET LR6 CR0 ; SET LR8 CR1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.yend }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.yend }} LR10 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR10 R0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR9 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.xend }} ox_{{wide}} ;;
    INC LR3 2 ; INC LR4 2 ; INC LR5 2 ; BLT.S LR9 {{ cr.panel_tail }} oy_{{wide}} ;;
    HALT ;;
{% endmacro %}
    # QF 0x118 is signed e1m6. The other format uses the two-digit bank.
    SET LR12 CR0 ; SET LR6 CR0 ;;
    INC LR6 255 ;;
    INC LR6 25 ;;
    BNE LR6 {{ qi }} fork_wide ;;
{% if special %}
{# LR0/LR12 hold persistent bias digits, R1 the inverse channel scale.
   The two lower cyclic slots receive one pair of input rows at a time. #}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR1 CR0 ;;
    INC LR0 255 ; INC LR12 255 ; INC LR1 255 ;;
    INC LR0 1 ; INC LR12 129 ; INC LR1 67 ;;
    LD.MULT R1 LR1 {{ cr.weights }} ; DEC LR13 1 ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR0 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR12 ; SET LR14 CR0 ; DEC LR9 1 ;;
    INC LR14 2 ;;
{% macro region(ey,ex,bank,taps,repeat) %}
{% set tag = ey ~ '_' ~ ex %}
edge_{{tag}}:
{% if bank != 2 %}
    SET LR1 CR0 ; SET LR6 LR{{3+taps[0][0][0]}} ;;
    {% for k in range(0,bank,255) %}INC LR1 {{ [255,bank-k]|min }} ;;{% endfor %}
    LD.MULT R0 LR1 {{ cr.weights }} ;;
{% endif %}
{% for (ay,ax),(by,bx) in taps %}
    {% set id = loop.index0 %}
    {% set scaled = ey == 1 and ex == 1 and loop.last %}
    {% set last = loop.last %}
    {% set next = taps[id+1][0][0] if not last else 0 %}
    {% if loop.first %}MULT.RC.VE LR0 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;{% endif %} LD.MULT.CYCLIC LR6 {{ cr.row_delta }} LR15 ; {% if loop.first and bank == 2 %}ADD LR6 LR3 CR1 ;{% elif ax %}INC LR6 {{ax}} ;{% endif %} SET LR8 LR{{3+by}} ; SET LR7 CR0 ;;
    {% if loop.first %}MULT.RC.VE LR12 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ;{% endif %} LD.MULT.CYCLIC LR8 {{ cr.yend if scaled else cr.row_delta }} LR10 ; {% if bx %}INC LR8 {{bx}} ;{% endif %} DEC LR7 1 ;;
dot_{{tag}}_{{id}}:
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 ; BLT.S LR7 LR13 dot_{{tag}}_{{id}} ;;
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; {% if last %}ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR15 ;{% else %}LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 ; SET LR6 LR{{3+next}} ;{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR15 {{ cr.yend }} LR15 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    MULT.RC.VV LR15 R1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; INC LR2 1 {% if ey == 1 and ex < 2 %}; SET LR1 {{ cr.tail }}.H ; LD.MULT R0 LR1 {{ cr.weights }}{% endif %} {% if repeat %}; BLT.S LR2 {{ cr.xend }} edge_{{tag}}{% endif %} ;;
{% endmacro %}
{% set edge_base = 6 + 15 * cout %}
{% set center_pairs = [((0,1),(2,1)),((1,0),(1,2)),((0,2),(2,0)),((0,0),(2,2)),((1,1),(1,1))] %}
{% for ey in range(3) %}
scan_{{ey}}:
    SET LR2 CR1 ;;
    {% for ex in range(3) %}
        {% if ey == 1 and ex == 1 %}
            {{ region(ey,ex,2,center_pairs,true) }}
        {% else %}
            {% set ns = namespace(valid=[]) %}
            {% for y in range(3) %}{% for x in range(3) %}
                {% if (ey != 0 or y != 0) and (ey != 2 or y != 2) and (ex != 0 or x != 0) and (ex != 2 or x != 2) %}{% set ns.valid = ns.valid + [(y,x)] %}{% endif %}
            {% endfor %}{% endfor %}
            {% set p = namespace(rows=[]) %}
            {% for i in range(0,ns.valid|length,2) %}{% set p.rows = p.rows + [(ns.valid[i],ns.valid[i+1])] %}{% endfor %}
            {{ region(ey,ex,edge_base + cout * ([0,2,5,7,0,10,13,15,18][ey*3+ex]),p.rows,ex == 1) }}
        {% endif %}
    {% endfor %}
    INC LR3 2 ; INC LR4 2 ; INC LR5 2 ;;
    {% if ey == 1 %}INC LR14 1 ; BLT.S LR14 {{ cr.input_hw }}.L scan_1 ;;{% elif ey == 0 %}INC LR14 1 ;;{% endif %}
{% endfor %}
    HALT ;;
{% else %}
    {{ pixels(false) }}
{% endif %}
fork_wide:
{% for i in range(0,3 + 5 * cout,255) %}
    INC LR12 {{ [255,3 + 5 * cout - i] | min }} ;;
{% endfor %}
    {{ pixels(true) }}
{% else %}
{% macro shift(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}

{% macro channel(i,tag) %}
{% set cur = 'LR15' if i % 2 == 0 else 'LR12' %}
{% set nxt = 'LR12' if i % 2 == 0 else 'LR15' %}
 MULT.RC.VE {{ cur }} LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 {% if i < 15 %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} {{ nxt }}{% else %}; BNE LR10 CR0 channels_{{tag}}{% endif %} ;;
{% endmacro %}

{% macro store(mask) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
{% endmacro %}

{% if dot %}
 {{ shift('LR12', cout - 3) }}
{% endif %}
 {{ shift('LR0', -padding) }}
 {{ shift('LR1', -padding * (in0_d3 + 1) * (chunks if kh == 3 and kw == 3 and padding == 1 and stride == 1 and cin in [128, 256] else 1)) }}
 oy:
 SET LR2 CR0 ;;
 {{ shift('LR2', -padding) }}
 ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
 {% for blockidx in range(2 if kh == 3 and kw == 3 and padding == 1 and stride == 1 and cin == 256 else 1) %}
 {% if cin != 256 or kh != 3 or kw != 3 or padding != 1 or stride != 1 %}block:{% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ;;
{% if kh == 3 and kw == 3 and padding == 1 and stride == 1 and cin in [128, 256] %}
 {% for y in range(3) %}
 {% for x in range(3) %}
 {% if y == 0 %}SET LR8 LR0 ;;{% elif y == 1 %}ADD LR8 LR0 CR1 ;;{% else %}SET LR8 LR0 ;; INC LR8 2 ;;{% endif %}
 BLT.S LR8 CR0 skip_tap_{{blockidx}}_{{y}}_{{x}} ;;
 BGE.S LR8 {{ cr.input_hw }}.L skip_tap_{{blockidx}}_{{y}}_{{x}} ;;
 {% if x == 0 %}SET LR8 LR2 ;;{% elif x == 1 %}ADD LR8 LR2 CR1 ;;{% else %}SET LR8 LR2 ;; INC LR8 2 ;;{% endif %}
 BLT.S LR8 CR0 skip_tap_{{blockidx}}_{{y}}_{{x}} ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip_tap_{{blockidx}}_{{y}}_{{x}} ;;
 SET LR9 LR14 ;;
 {% if x %}INC LR9 {{ x * chunks }} ;;{% endif %}
 {% for chunk in range(chunks) %}
 SET LR10 CR0 ;; INC LR10 128 ;;
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
 {% for tag in range(2 if precise else 1) %}
 {% if tag %}SET LR10 CR0 ; SET LR11 {{ cr.full }}.H ;; INC LR10 128 ;;{% endif %}
 tap_channels_{{blockidx}}_{{y}}_{{x}}_{{tag}}_{{chunk}}:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; DEC LR10 {{ 8 if cin == 256 else 16 }} ;;
 {% for i in range(8 if cin == 256 else 16) %}
 {% set cur = 'LR15' if i % 2 == 0 else 'LR12' %}
 {% set nxt = 'LR12' if i % 2 == 0 else 'LR15' %}
 MULT.RC.VE {{ cur }} LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 {% if i < (7 if cin == 256 else 15) %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} {{ nxt }}{% else %}; BNE LR10 CR0 tap_channels_{{blockidx}}_{{y}}_{{x}}_{{tag}}_{{chunk}}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% if chunk + 1 < chunks %}INC LR9 1 ;;{% endif %}
 {% endfor %}
 B end_tap_{{blockidx}}_{{y}}_{{x}} ;;
 skip_tap_{{blockidx}}_{{y}}_{{x}}:
 ADD LR4 LR4 {{ cr.panel_tail }}.L ;;
 end_tap_{{blockidx}}_{{y}}_{{x}}:
 {% endfor %}
 {% if y < 2 %}{{ shift('LR14', in0_d3 * chunks) }}{% endif %}
 {% endfor %}
{% else %}
 ky:
 ADD LR7 LR0 LR5 ; SET LR6 CR0 ;;
 BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;
 kx:
 ADD LR8 LR2 LR6 ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 ADD LR9 LR14 LR6 ;;
{% if chunks > 1 %}
 SET LR7 LR9 ;;
 {% for i in range(chunks - 1) %} ADD LR9 LR9 LR7 ;; {% endfor %}
{% endif %}
 SET LR7 CR0 ;;
 INC LR7 {{ chunks }} ;;
 chunk:
{% if dot %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR15 ;;
 LD.MULT R0 LR4 {{ cr.weights }} ; SET LR11 {{ cr.full }}.H ;;
 {% if cout > 1 %}
 dot_lane:
 MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR11 1 ; LD.MULT R0 LR4 {{ cr.weights }} ; INC LR4 1 ; BLT.S LR11 LR12 dot_lane ;;
 {% endif %}
 MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR4 1 ; INC LR11 1 ;;
{% else %}
 SET LR10 {{ cr.panel_tail }}.H ; BEQ LR7 CR1 chunk_load ;;
 SET LR10 CR0 ;;
 INC LR10 128 ;;
 chunk_load:
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
 {% for tag in range(2 if precise else 1) %}
 {% if tag %}
 SET LR10 CR0 ; SET LR11 {{ cr.full }}.H ;;
 INC LR10 128 ;;
 {% endif %}
 channels_{{tag}}:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; DEC LR10 16 ;;
 {% for i in range(16) %}{{ channel(i,tag) }}{% endfor %}
 {% endfor %}
{% endif %}
 DEC LR7 1 ; INC LR9 1 ; BNE LR7 CR1 chunk ;;
 B next ;;
 skip:
 ADD LR4 LR4 {{ cr.panel_tail }}.L ;;
 next:
 INC LR6 1 ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;
 B next_row ;;
 skip_row:
 {% for x in range(kw) %} ADD LR4 LR4 {{ cr.panel_tail }}.L ;; {% endfor %}
  next_row:
  INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
{% endif %}
 {% if kh == 3 and kw == 3 and padding == 1 and stride == 1 and cin == 256 %}
 {{ store(cr.full ~ '.L') }}
 INC LR13 1 ;;
 {% else %}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 {{ store(cr.tail ~ '.L') }}
 INC LR13 1 ; B advance ;;
 fullstore:
 {{ store(cr.full ~ '.L') }}
 INC LR13 1 ; B block ;;
 {% endif %}
 {% endfor %}
 advance:
 INC LR1 {{ stride * (chunks if kh == 3 and kw == 3 and padding == 1 and stride == 1 and cin in [128, 256] else 1) }} ; INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.xend }} ox ;;
 ADD LR1 LR1 {{ cr.row_delta }} ; INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
{% endif %}
