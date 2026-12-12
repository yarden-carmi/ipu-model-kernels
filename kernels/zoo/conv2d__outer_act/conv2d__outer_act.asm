{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.sizes ~ '.L' %}
{% set tail = cr.sizes ~ '.H' %}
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
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% endif %}
{% set prev = namespace(n=0) %}
{% for t in taps %}
{% if precise %}
{% if t == 4 %}
    MULT.RC.VV LR9 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% else %}
    {{ weight(2*t+2-prev.n, 'R0') }}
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
{% macro phase(label, ky, first, last) %}
    {{sw(ky*3,'LR0')}} ; SET LR4 LR{{ky+1}} ; SET LR14 CR0 ;;
    {{sw(ky*3+1,'LR9')}} ; SET LR15 CR1 ;;
    {% if ky == 2 %}LD.MULT.CYCLIC LR11 {{cr.weights}} LR10{% else %}{{sw(ky*3+2,'LR10')}}{% endif %} ;;
{% if first %}
    LD.MULT R1 LR0 {{cr.weights}} ;;
{% else %}
    LD.MULT R1 LR15 {{cr.partial}} ;;
{% endif %}
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.in0}} ;;
    B {{label}}_center ;;
{{label}}_loop:
    MULT.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.in0}} ;;
    {{mac('LR0','R0')}} ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.in0}} ;;
{{label}}_center:
    {{mac('LR9','R0')}} ; INC LR4 1 ; INC LR14 1 {% if last %}; INC LR5 1 {% endif %}; LD.MULT R0 LR4 {{cr.in0}} ;;
    {{mac('LR10','R0')}} ; {% if last %}{{store()}}{% else %}ACTIVATE.QUANTIZE identity {{tail}} {{qi}} {{cr.partial}} LR14{% endif %} {% if not first %}; INC LR15 1 ; LD.MULT R1 LR15 {{cr.partial}}{% endif %} ; BLT.S LR14 {{cr.phase_x}}.L {{label}}_loop ;;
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
    ADD LR12 LR12 {{cr.ystep}}.L ; SET LR13 CR1 ;;
phase_y:
    SUB LR1 LR12 {{cr.pitch}}.L ; SET LR2 LR12 ; ADD LR3 LR12 {{cr.pitch}}.L ;;
    {{phase('upper',0,true,false)}}
    {{phase('center',1,false,false)}}
    {{phase('lower',2,false,true)}}
    ADD LR12 LR12 {{cr.ystep}}.L ; INC LR13 1 ; BLT.S LR13 {{cr.phase_x}}.H phase_y ;;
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
