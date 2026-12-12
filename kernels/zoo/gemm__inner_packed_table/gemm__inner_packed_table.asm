{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set od = cr.out_ds ~ '.L' %}
{% set w = in0_d3 %}
{% set groups = (in0_d2+8)//9 %}
{% set physical = (9*w+127)//128 %}
{% set pitch = groups*physical %}
{% set fn = 'identity' if act_out0 == 'hardswish' else 'generic' %}

{% macro imm(r,v) %}
    SET {{ r }} CR0 ;;
    {% for i in range(v.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
    {% if (v//(2**i))%2 %}INC {{ r }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}

{% macro guard(i) %}
    {% if i %}SET LR7 CR0 ;; INC LR7 {{ i }} ; LD.MULT R0 LR7 {{ cr.guard }} ;;{% else %}LD.MULT R0 LR0 {{ cr.guard }} ;;{% endif %}
{% endmacro %}

{# Narrow output formats need a separate scale for each spatial row. #}
{% macro precise_activation() %}
    {{ imm('LR10',513) }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR10 ;;
    {{ guard(0) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; SET LR8 CR0 ;;
    {{ guard(8) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR7 3 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.guard }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ;;
    SET LR9 LR10 ;; DEC LR9 3 ;;
precise_sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ; BLT.S LR8 LR9 precise_sample ;;
    INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    SET LR8 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
precise_sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; BLT.S LR8 LR9 precise_sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR10 ;;
    DEC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ; INC LR7 3 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ; INC LR7 7 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; DEC LR7 2 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.guard }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
{% endmacro %}

{% macro activate() %}
{% if act_out0 == 'hardswish' %}
    {% set samples = 4 if physical == 1 and in0_d2 > 1 else 8 %}
    LD.MULT R0 LR0 {{ cr.guard }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR9 {{ 2 if samples == 4 else 20 }} ; LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.guard }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ;;
    {% for i in range(samples-1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ;;
    {% endfor %}
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.guard }} ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    {% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD{{ '.FIRST' if loop.first else '' }}{% if not loop.last %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0{% endif %} ;;
    {% endfor %}
{% elif act_out0 == 'hardsigmoid' %}
    SET LR9 CR1 ; LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.guard }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
{% endif %}
{% endmacro %}

{# One packed spatial row: broadcast each weight across all pixels. #}
{% macro dot(count, label, mask=0) %}
    {% for part in range(3) %}
    SET LR9 LR7 ; SET LR8 CR0 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR6 1 {% if count > 1 %}; DEC LR8 1{% endif %} ;;
    {% if count > 1 %}
{{ label }}_{{ part }}:
    MULT.RC.VE LR0 LR8 {{ mask }} LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.tap_last }}.{{ 'L' if count == 128 else 'H' }} {{ label }}_{{ part }} ;;
    {% endif %}
    MULT.RC.VE LR0 LR8 {{ mask }} LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if count > 1 %}; INC LR8 1{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro accumulate(tag, mask) %}
    SET LR6 LR1 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
{% for part in range(3) %}
    MULT.VE LR0 CR1 {{ mask }} LR0 {{ ds }} {{ iq }} ; ACC.ADD{{ '.FIRST' if loop.first else '' }} ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{ cr.coeff }}{% endif %} ;;
{% endfor %}
{% if k >= 128 %}
    SET LR10 CR0 ;; INC LR10 {{ k//128 }} ;;
    {{ imm('LR11',128*pitch) }}
{{ tag }}_chunk:
    {{ dot(128,tag ~ '_full',mask) }}
    ADD LR7 LR7 LR11 ; DEC LR10 1 ; BGT.S LR10 CR1 {{ tag }}_chunk ;;
{% endif %}
{% if k % 128 %}
    {{ dot(k%128,tag ~ '_tail',mask) }}
{% endif %}
{% endmacro %}

{% macro unpack(count, tag) %}
{% if physical == 1 %}
    SET LR8 LR12 ; SET LR9 LR13 ;;
    SET LR10 LR12 ; SET LR11 LR13 ;;
    {% if w < 8 %}ADDBI LRD8 {{ w-8 }} ; ADDBI LRD10 {{ w-8 }} ;;{% endif %}
    {% for y in range(count) %}
    {% if w <= 8 %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; {% if y %}ADDBI LRD8 {{ w }} ;{% endif %} ACC.RESHAPE LRD8 LRD10 {{ 8-w }} ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ fn }} {{ od }} {{ oq }} {{ cr.out0 }} LR3 ;;
    {% else %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; {% if y %}ADDBI LRD8 8 ; ADDBI LRD10 {{ 8-w }} ;{% endif %} ACC.RESHAPE LRD8 LRD10 0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ADDBI LRD8 {{ w-8 }} ; ADDBI LRD10 {{ w-8 }} ; ACC.RESHAPE LRD8 LRD10 0 ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ fn }} {{ od }} {{ oq }} {{ cr.out0 }} LR3 ;;
    {% endif %}
    {% endfor %}
{% else %}
    {% for y in range(count) %}
        {% set span = namespace(x=0) %}
        {% for j in range(5) %}
            {% if span.x < w %}
                {% set s = (y*w+span.x)%128 %}
                {% set size = [8,w-span.x,128-s]|min %}
    SET LR8 LR12 ; SET LR9 LR13 ; SET LR10 LR12 ;;
    SET LR11 LR13 ;;
    {% if size < 8 %}ADDBI LRD8 {{ size-8 }} ; ADDBI LRD10 {{ size-8 }} ;;{% endif %}
    MULT.VE {{ 'LR15' if y*w+span.x >= 128 else 'LR0' }} CR1 0 LR0 {{ ds }} {{ oq }} ; ADDBI LRD8 {{ s }} ; ADDBI LRD10 {{ span.x }} ; ACC.RESHAPE LRD8 LRD10 {{ 8-size }} {% if span.x+size == w %}; INC LR3 1 ; ACTIVATE.QUANTIZE {{ fn }} {{ od }} {{ oq }} {{ cr.out0 }} LR3{% endif %} ;;
                {% set span.x = span.x+size %}
            {% endif %}
        {% endfor %}
    {% endfor %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
{% if physical == 1 and in0_d2 > 1 and act_out0 == 'hardswish' %}
    BGE.S {{ oq }} {{ cr.out_ds }}.H batch ;;
    {{ imm('LR10',512) }}
    {{ guard(7) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR10 ;;
{% endif %}
batch:
    SET LR1 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR14 CR0 ;;
group:
    {% if physical == 1 and in0_d2 > 1 and act_out0 == 'hardswish' %}BLT.S {{ oq }} {{ cr.out_ds }}.H isolated_group ;;{% endif %}
    SET LR15 CR0 ;;
packed_row:
    ADD LR7 LR2 LR14 ;;
    ADD LR7 LR7 LR15 ;;
    {{ accumulate('packed',0) }}
    {{ activate() }}
{% if in0_d2 == 1 and physical == 1 %}
    INC LR3 1 ; ACTIVATE.QUANTIZE {{ fn }} {{ od }} {{ oq }} {{ cr.out0 }} LR3 ;;
{% else %}
    SET LR7 LR15 ;;
    INC LR7 8 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ; INC LR15 1 ;;
    {% if physical == 2 %}BEQ LR15 CR1 packed_row ;;{% endif %}
    SET LR7 CR0 ;;
    INC LR7 8 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    {% if physical == 2 %}INC LR7 1 ; LD.MULT R1 LR7 {{ cr.tmp }} ;{% endif %}
    {% if physical == 2 %}SET LR15 CR0 ;; INC LR15 128 ;;{% endif %}
    {% if groups > 1 and in0_d2 % 9 %}BEQ LR14 LR4 tail_unpack ;;{% endif %}
    {{ unpack(9 if groups > 1 or in0_d2 >= 9 else in0_d2, 'full') }}
    {% if groups > 1 and in0_d2 % 9 %}
    B group_end ;;
tail_unpack:
    {{ unpack(in0_d2%9,'tail') }}
    {% endif %}
    {% if physical == 1 and act_out0 == 'hardswish' %}B group_end ;;
isolated_group:
    SET LR15 CR0 ;;
isolated_row:
    LD.MASK LR15 {{ cr.masks }} ; ADD LR7 LR2 LR14 ;;
    {{ accumulate('isolated',0) }}
    {{ precise_activation() }}
    SET LR8 LR12 ; SET LR9 LR13 ; SET LR7 CR0 ;;
    SET LR10 LR12 ; SET LR11 LR13 ;;
    {% for i in range(w.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD LR7 LR7 LR7 ;;{% endif %}
    {% if (w//(2**i))%2 %}ADD LR7 LR7 LR15 ;;{% endif %}
    {% endfor %}
    {% if w <= 8 %}
    {% if w < 8 %}ADDBI LRD8 {{ w-8 }} ; ADDBI LRD10 {{ w-8 }} ;;{% endif %}
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ oq }} ; ADDB LRD8 LR7 ; ACC.RESHAPE LRD8 LRD10 {{ 8-w }} ;;
    {% else %}
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ oq }} ; ADDB LRD8 LR7 ; ACC.RESHAPE LRD8 LRD10 0 ;;
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ oq }} ; ADDBI LRD8 {{ w-8 }} ; ADDBI LRD10 {{ w-8 }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    {% endif %}
    {{ guard(19) }}
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 1 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; DEC LR7 3 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.guard }} LR0 ;;
    MULT.RC.VE LR0 LR0 1 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR3 1 ; ACTIVATE.QUANTIZE identity {{ od }} {{ oq }} {{ cr.out0 }} LR3 ;;
    SET LR7 CR0 ;;
    {% if groups > 1 and in0_d2 % 9 %}BEQ LR14 LR4 isolated_tail ;;{% endif %}
    INC LR7 {{ [9,in0_d2]|min - 1 }} ;;
    {% if groups > 1 and in0_d2 % 9 %}B isolated_next ;;
isolated_tail:
    INC LR7 {{ in0_d2%9 - 1 }} ;;
isolated_next:
    {% endif %}
    INC LR15 1 ; BLT.S LR15 LR7 isolated_row ;;
    {% endif %}
group_end:
    INC LR14 {{ physical }} ; BLT.S LR14 LR4 group ;;
{% endif %}
    SET LR1 LR6 ; INC LR5 1 ; BLT.S LR5 {{ cr.channel_last }} channel ;;
{% if in0_d0 > 1 %}
    {{ imm('LR7',in0_d1*pitch) }}
    {{ imm('LR11',(in0_d0-1)*in0_d1*pitch) }}
    ADD LR2 LR2 LR7 ; BLT.S LR2 LR11 batch ;;
{% endif %}
    HALT ;;
