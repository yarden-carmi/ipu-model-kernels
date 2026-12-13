{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.sizes ~ '.L' %}
{% set tail = cr.sizes ~ '.H' %}
{% set dw = cin == groups == cout and cout <= 128 and kh == 3 and kw == 3 and padding == 1 and out0_d2 >= 3 and out0_d3 >= 3 %}
{% if not dw %}
{% set chunks = (cin + 127) // 128 %}
{% macro tap() %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR8 {{ds}} ; LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR8 {{ds}} ; INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ;;
    DEC LR5 1 ; SUB LR2 LR2 {{cr.ystep}}.L ; DEC LR1 {{padding}} ;;
dense_y:
    SET LR3 CR0 ; SET LR4 LR2 ;;
    DEC LR3 {{padding}} ; SUB LR4 LR4 {{cr.ystep}}.H ;;
dense_x:
    SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR6 1 ;;
dense_block:
    SET LR8 CR0 ;;
dense_channel:
    LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ; SET LR9 LR1 ; SET LR10 LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; AGG.SUM.FIRST LR8 {{ds}} ; LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR8 {{ds}} ;;
{% if kh == 3 and kw == 3 %}
    {% for y in range(3) %}
    {% set ylo = y < padding %}
    {% set yhi = (out0_d2 - 1) * stride - padding + y >= in0_d2 %}
    {% if ylo or yhi %}
    SET LR9 LR1 ;;
    {% if y %}INC LR9 {{y}} ;;{% endif %}
    {% if ylo %}BLT.S LR9 CR0 sy{{y}} ;;{% endif %}
    {% if yhi %}BGE.S LR9 {{cr.ybound}}.L sy{{y}} ;;{% endif %}
    {% endif %}
    SET LR11 LR10 ;;
    {% for x in range(3) %}
    {% set xlo = x < padding %}
    {% set xhi = (out0_d3 - 1) * stride - padding + x >= in0_d3 %}
    {% if xlo or xhi %}
    SET LR12 LR3 ;;
    {% if x %}INC LR12 {{x}} ;;{% endif %}
    {% if xlo %}BLT.S LR12 CR0 sx{{y}}_{{x}} ;;{% endif %}
    {% if xhi %}BGE.S LR12 {{cr.xbound}}.L sx{{y}}_{{x}} ;;{% endif %}
    {% endif %}
    {% for c in range(chunks) %}{{tap()}}{% endfor %}
    {% if xlo or xhi %}
    B nx{{y}}_{{x}} ;;
sx{{y}}_{{x}}:
    INC LR6 {{2 * chunks}} ; INC LR11 {{chunks}} ;;
nx{{y}}_{{x}}:
    {% endif %}
    {% endfor %}
    {% if ylo or yhi %}
    B ny{{y}} ;;
sy{{y}}:
    INC LR6 {{6 * chunks}} ;;
ny{{y}}:
    {% endif %}
    {% if not loop.last %}ADD LR10 LR10 {{cr.pitch}}.L ;;{% endif %}
    {% endfor %}
{% else %}
ky:
    BLT.S LR9 CR0 skip_y ;;
    BGE.S LR9 {{cr.ybound}}.L skip_y ;;
    SET LR12 LR3 ; SET LR11 LR10 ;;
kx:
    BLT.S LR12 CR0 skip_x ;;
    BGE.S LR12 {{cr.xbound}}.L skip_x ;;
    {% for c in range(chunks) %}{{tap()}}{% endfor %}
    B next_x ;;
skip_x:
    INC LR6 {{2 * chunks}} ; INC LR11 {{chunks}} ;;
next_x:
    INC LR12 1 ;;
    SUB LR13 LR12 LR3 ;;
    BLT.S LR13 {{cr.tap_offsets_a}}.L kx ;;
    B next_y ;;
skip_y:
    INC LR6 {{2 * chunks * kw}} ;;
next_y:
    INC LR9 1 ; ADD LR10 LR10 {{cr.pitch}}.L ;;
    SUB LR13 LR9 LR1 ;;
    BLT.S LR13 {{cr.tap_offsets_a}}.H ky ;;
{% endif %}
    INC LR8 1 ;;
    BLT.S LR8 {{cr.tap_offsets_b}}.L dense_channel ;;
    INC LR7 1 ; INC LR5 1 ;;
    {% if cout % 128 and cout > 128 %}
    BGE.S LR7 {{cr.tap_offsets_b}}.H dense_tail ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{ds if cout >= 128 else tail}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    BLT.S LR7 {{cr.tap_offsets_b}}.H dense_block ;;
    {% if cout % 128 and cout > 128 %}
    B dense_next ;;
dense_tail:
    ACTIVATE.QUANTIZE {{act_out0}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
dense_next:
    {% endif %}
    INC LR3 {{stride}} ; INC LR4 {{stride * chunks}} ;;
    BLT.S LR3 {{cr.phase_x}}.L dense_x ;;
    INC LR1 {{stride}} ;;
    {% for s in range(stride) %}ADD LR2 LR2 {{cr.pitch}}.L ;;{% endfor %}
    BLT.S LR1 {{cr.phase_x}}.H dense_y ;;
    HALT ;;
{% else %}
{% set precise = cout <= 32 %}
{% set phased = not precise and stride == 2 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and out0_d3 >= 4 %}
{% macro store() %}ACTIVATE.QUANTIZE {{act_out0}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR5{% endmacro %}
{% set wi = [cr.tap_offsets_a ~ '.L', cr.tap_offsets_a ~ '.H', cr.tap_offsets_b ~ '.L', cr.tap_offsets_b ~ '.H', cr.pitch ~ '.H', cr.ystep ~ '.H', cr.xbound ~ '.H', cr.ybound ~ '.H'] %}
{% macro sw(t, slot='LR11') %}SET LR6 {{wi[t]}} ; LD.MULT.CYCLIC LR6 {{cr.weights}} {{slot}}{% endmacro %}
{% macro mac(slot, reg) %}MULT.RC.VV {{slot}} {{reg}} 0 LR0 {{ds}} {{qi}} ; ACC.ADD{% endmacro %}
{# Keep the center-column coefficients resident. Side taps share the fourth slot. #}
{% macro weight(t, target, cyclic=false) %}
    INC LR6 {{ t }} ; {% if cyclic %}LD.MULT.CYCLIC LR6 {{cr.weights}} {{target}}{% else %}LD.MULT {{target}} LR6 {{cr.weights}}{% endif %} ;;
{% endmacro %}
{% macro input(t) %}
    {% if t%3 %}ADD LR4 LR{{1+t//3}} {{'CR1' if t%3 == 1 else 'LR15'}} ;{% else %}SET LR4 LR{{1+t//3}} ;{% endif %}
    {% if (not precise and t%3 == 1) or (precise and t == 4) %}LD.MULT R0 LR4 {{ cr.in0 }}{% else %}LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR11{% endif %}
{% endmacro %}
{% macro pixel(y, x, ys, xs) %}
{% set taps = [] %}
{% for ky in ys %}{% for kx in xs %}{% set _ = taps.append(ky*3+kx) %}{% endfor %}{% endfor %}
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ; SET LR6 CR0 ; {{ input(taps[0]) }} ;;
{% if precise %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD {% if taps[0] != 4 %}; INC LR6 {{2*taps[0]+2}} ; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
{% endif %}
{% set prev = namespace(n=2*taps[0]+2 if precise and taps[0] != 4 else 0) %}
{% for t in taps %}
{% if precise %}
{% if t == 4 %}
    MULT.RC.VV LR9 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% else %}
    {% if not loop.first %}{{ weight(2*t+2-prev.n, 'R0') }}{% endif %}
    MULT.RC.VV LR11 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% set prev.n = 2*t+3 %}
{% endif %}
{% elif t%3 != 1 %}{{ weight(t+1-prev.n, 'R0') }}{% set prev.n = t+1 %}{% endif %}
    MULT.RC.VV {{ 'LR10' if precise and t == 4 else ('LR' ~ (9+t//3) if not precise and t%3 == 1 and t//3 < 2 else ('LR0' if not precise and t%3 == 1 else 'LR11')) }} R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD
{% if not loop.last %} ; {{ input(taps[loop.index]) }}
{% else %}
    ; ACTIVATE.QUANTIZE {{act_out0}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR5
    ; INC LR1 {{stride}} ; INC LR2 {{stride}} ; INC LR3 {{stride}}
{% if x == 'mid' %} ; BLT.S LR2 LR7 {{y}}_mid {% endif %}
{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro scan(y, ys) %}
    SET LR2 LR12 ; SUB LR1 LR12 {{cr.pitch}}.L ; ADD LR3 LR12 {{cr.pitch}}.L ;;
    ADD LR7 LR12 {{cr.xbound}}.L ;;
    {{ pixel(y,'left',ys,[1,2]) }}
{{y}}_mid:
    {{ pixel(y,'mid',ys,[0,1,2]) }}
{% if stride == 1 or in0_d3%2 %}
    {{ pixel(y,'right',ys,[0,1]) }}
{% endif %}
{% endmacro %}
{# Keep all three horizontal weights resident for each scanline pass.
   Partial sums use one scratch scanline; only the last pass applies ReLU.
   Scratch row 0 is unused and the last row absorbs the final prefetch. #}
{% macro phase_right(label, first, last) %}
    {{mac('LR9','R0')}} ; INC LR4 1 ; INC LR14 1 {% if last %}; INC LR5 1 {% endif %}; LD.MULT R0 LR4 {{cr.in0}} ;;
    {{mac('LR10','R0')}} ; {% if last %}{{store()}}{% else %}ACTIVATE.QUANTIZE identity {{tail}} {{qi}} {{cr.partial}} LR14{% endif %} {% if not first %}; INC LR15 1 ; LD.MULT R1 LR15 {{cr.partial}}{% endif %} ; BLT.S LR14 {{cr.phase_x}}.L {{label}}_loop ;;
{% endmacro %}
{% macro phase(label, ky, first, last) %}
    {{sw(ky*3,'LR0')}} ; SET LR4 LR{{ky+1}} ; SET LR14 CR0 ;;
    {{sw(ky*3+1,'LR9')}} ; SET LR15 CR1 ;;
    {% if ky == 2 %}LD.MULT.CYCLIC LR11 {{cr.weights}} LR10{% else %}{{sw(ky*3+2,'LR10')}}{% endif %} ;;
{% if first %}
    LD.MULT R1 LR0 {{cr.weights}} ;;
{% else %}
    LD.MULT R1 LR15 {{cr.partial}} ;;
{% endif %}
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.in0}} ; B {{label}}_center ;;
{{label}}_loop:
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.in0}} ;;
    {{mac('LR0','R0')}} ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.in0}} ;;
{{label}}_center:
    {{ phase_right(label, first, last) }}
{% endmacro %}
{# Reuse the two right-hand inputs as the next pixel's left-hand inputs.
   The middle-left coefficient shares its cyclic slot with middle-right. #}
{% macro upper_pair(edge, last=false) %}
{% if edge %}
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    {{mac('LR9','R1')}} ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR9 ;;
{% endif %}
    {{mac('LR10','R0')}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    {{mac('LR11','R0')}} ; INC LR4 2 ; LD.MULT R1 {{'LR4' if edge else 'LR0'}} {{cr.in0 if edge else cr.weights}} ;;
{% if not edge %}
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT R1 LR4 {{cr.in0}} ;;
{% endif %}
    {{mac('LR9','R1')}} ; INC LR14 1 ; ACTIVATE.QUANTIZE identity {{tail}} {{qi}} {{cr.partial}} LR14 ; {% if last %}SET LR6 {{wi[4]}} ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR0{% else %}LD.MULT.CYCLIC LR7 {{cr.weights}} LR9{% endif %} {% if not edge and not last %}; BLT.S LR14 LR15 pair_loop{% endif %} ;;
{% endmacro %}

{% macro finish_pixel(edge, last=false) %}
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    {{mac('LR0','R0')}} {% if edge %}; INC LR3 1 {% endif %}; LD.MULT R0 LR3 {{cr.in0}} ; INC LR2 1 ;;
{% if not edge %}
    {{mac('LR9','R0')}} ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% endif %}
    {{mac('LR10','R0')}} ; INC LR3 1 ; INC LR5 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    {{mac('LR11','R0')}} ; {{store()}} {% if last %}; ADD LR12 LR12 {{cr.ystep}}.L ; INC LR13 1 ; BLT.S LR13 {{cr.phase_x}}.H phase_y{% else %}; INC LR15 1 ; LD.MULT R1 LR15 {{cr.partial}} {% if not edge %}; BLT.S LR15 LR14 finish_loop{% endif %}{% endif %} ;;
{% endmacro %}
{% if phased %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR8 CR0 ;;
    INC LR9 128 ; INC LR10 255 ; INC LR8 128 ;;
    INC LR10 1 ; DEC LR5 1 ; DEC LR12 1 ;;
    SET LR11 CR0 ;;
    INC LR11 9 ;;
    SET LR2 LR12 ; ADD LR3 LR12 {{cr.pitch}}.L ;;
    {{phase('top_midrow',1,true,false)}}
    {{phase('top_lowrow',2,false,true)}}
    ADD LR12 LR12 {{cr.ystep}}.L ; SET LR13 CR1 ; ADD LR11 LR10 LR8 ;;
phase_y:
    {{sw(0,'LR0')}} ; SUB LR1 LR12 {{cr.pitch}}.L ; SET LR14 CR0 ;;
    {{sw(1,'LR10')}} ; SET LR2 LR12 ; SET LR4 LR12 ;;
    {{sw(2,'LR11')}} ; SET LR7 {{wi[3]}} ; ADD LR3 LR12 {{cr.pitch}}.L ;;
    {{sw(5,'LR9')}} ; SET LR15 {{cr.phase_x}}.L ;;
    LD.MULT R1 LR0 {{cr.weights}} ; DEC LR15 2 ;;
    {{upper_pair(true)}}
pair_loop:
    {{upper_pair(false)}}
    {{upper_pair(false, true)}}
    {{sw(6,'LR9')}} ; SET LR15 CR1 ; DEC LR14 1 ;;
    {{sw(7,'LR10')}} ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR11 ;;
    LD.MULT R1 LR15 {{cr.partial}} ;;
    {{finish_pixel(true)}}
finish_loop:
    {{finish_pixel(false)}}
    {{finish_pixel(false, true)}}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ; SET LR12 CR0 ; DEC LR5 1 ; LD.MULT R1 LR0 {{cr.weights}} ;;
    SET LR9 LR8 ; SET LR10 LR8 ; SET LR11 LR8 ;;
    INC LR10 128 ; INC LR11 128 ; DEC LR12 1 ;;
    INC LR11 128 ; SET LR6 CR0 ; SET LR15 CR1 ;;
    INC LR15 1 ;;
{% if not precise %}
    {{ weight(2,'LR9',true) }}
    {{ weight(3,'LR10',true) }}
    {{ weight(3,'LR0',true) }}
{% else %}
    {{ weight(1,'LR0',true) }}
    {{ weight(9,'LR9',true) }}
    {{ weight(1,'LR10',true) }}
{% endif %}
    {{ scan('top',[1,2]) }}
    ADD LR12 LR12 {{cr.ystep}}.L ; SET LR13 CR1 ;;
middle_y:
    {{ scan('middle',[0,1,2]) }}
    ADD LR12 LR12 {{cr.ystep}}.L ; INC LR13 1 ; BLT.S LR13 {{cr.ybound}}.L middle_y ;;
{% if stride == 1 or in0_d2%2 %}
    {{ scan('bottom',[0,1]) }}
{% endif %}
    HALT ;;
{% endif %}
{% endif %}
