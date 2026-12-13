{# Work in transposed spatial coordinates so output height occupies lanes. #}
{% set in0_d2, in0_d3 = in0_d3, in0_d2 %}
{% set out0_d2, out0_d3 = out0_d3, out0_d2 %}
{% set kh, kw = kw, kh %}
{% set ip = (in0_d3 + 127) // 128 %}
{% set op = (out0_d3 + 127) // 128 %}
{% set sp = ((out0_d3 - 1) * stride + 128) // 128 %}
{% set kc = 128 // kw %}
{% set packed = false %}
{% set direct = not packed and stride == 1 and (out0_d3 % 16 == 0 or out0_d3 <= 128) and out0_d3 <= 384 and kw <= 3 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}

{% macro adjust(reg, amount) %}
{% for i in range(0, amount | abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ [255, (amount | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}

{% macro products(advance, branch, tag, base=false) %}
    {% for x in range(kw) %}
    MULT.RC.VE LR14 LR15 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; {% if base and loop.first %}SET LR14 LR4{% else %}INC LR14 1{% endif %} ; INC LR15 1 ;;
    MULT.RC.VE LR14 LR11 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; ADD LR11 LR15 LR12{% if loop.last and advance %} ; INC LR9 {{advance}}{% endif %}{% if loop.last and branch %} ; {{branch}} LR15 LR13 {{tag}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{# One segment of a packed row, or one aligned block for the repacker.
   As in the seed, keep two coefficient digits and skip padded tap rows. #}
{% macro block(tag, origin, mi, first) %}
    {% set b = [0, origin // 128] | max %}
    {% set shift = origin - 128 * b %}
    {% set left = b > 0 and shift < padding %}
    {% set right = b + 1 < ip and shift + kw - padding > 1 %}
    SET LR11 CR0 ; SET LR8 LR5 ; SET LR6 LR3 ;;
    {% if direct %}
    SET LR4 CR0 ;;
    {{adjust('LR4', 128 + shift - padding)}}
    {% endif %}
    {% if mi %}INC LR11 {{mi}} ;;{% endif %}
    LD.MASK LR11 {{cr.masks}} ; SET LR7 LR2 ; DEC LR8 1 ;;
    {% if bias %}
    LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ;;
    MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ;;
    MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD ;;
    {% else %}
    {% if first %}MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;{% endif %}
    INC LR8 2 ;;
    {% endif %}
ky_{{tag}}:
    ADD LR10 LR8 {{cr.kyend}} ; SET LR9 LR7 ;;
    {% if padding %}
    BLT.S LR6 CR0 skip_{{tag}} ;;
    BGE.S LR6 {{cr.height}} skip_{{tag}} ;;
    {% endif %}
    {% if b %}INC LR9 {{b}} ;;{% endif %}
coeff_{{tag}}:
    LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ; SET LR13 CR0 ;;
    LD.MULT R1 LR8 {{cr.weights}} ; INC LR8 1 ; SET LR15 CR0 ;;
    {% if cin > kc and cin % kc %}
    INC LR13 {{kc*kw-1}} ; BLT.S LR8 LR10 start_{{tag}} ;;
    DEC LR13 {{(kc-cin%kc)*kw}} ;;
start_{{tag}}:
    {% else %}
    INC LR13 {{[cin,kc]|min * kw-1}} ;;
    {% endif %}
    DEC LR15 1 ;;
ic_{{tag}}:
    {% if packed %}
    {% for slot in range(3) %}
    {% set start = slot * in0_d3 %}
    {% set ib = start // 128 %}
    {% set off = start % 128 %}
    {% if ib %}ADD LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR12 ;;
    {% else %}LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ;;
    {% endif %}
    {% if off + in0_d3 > 128 %}
    ADD LR11 LR9 CR1 ; ADD LR14 LR12 LR12 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    {% endif %}
    SET LR14 LR12 ;;
    {{adjust('LR14', off - 4)}}
    {% if slot < 2 %}
    {{products(0, 'BGE.S', 'coeff_next_' ~ tag)}}
    {% else %}
    {{products(2, 'BLT.S', 'ic_' ~ tag)}}
    {% endif %}
    {% endfor %}
coeff_next_{{tag}}:
    {% else %}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ;;
    {% if left %}
    SUB LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    {% endif %}
    {% if right %}
    ADD LR11 LR9 CR1 ; ADD LR14 LR12 LR12 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    {% endif %}
    {% if not direct %}
    SET LR14 LR12 ;;
    {{adjust('LR14', shift - padding - 1)}}
    {% endif %}
    {{products(ip, 'BLT.S', 'ic_' ~ tag, direct)}}
    {% endif %}
    BLT.S LR8 LR10 coeff_{{tag}} ;;
    {% if padding %}
    B next_{{tag}} ;;
skip_{{tag}}:
    SET LR8 LR10 ;;
    {% endif %}
next_{{tag}}:
    INC LR6 1 ; ADD LR7 LR7 {{cr.pitch}} ; ADD LR11 LR3 CR1 ;;
    {% if kh > 1 %}INC LR11 {{kh - 1}} ;;{% endif %}
    BLT.S LR6 LR11 ky_{{tag}} ;;
{% endmacro %}

{% macro store() %}
    {% if op == 1 %}
    {{adjust('LR1', out0_d2)}}
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.out0}} LR1 ;;
    {% else %}
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
{% endmacro %}

{# Copy only completed sums for geometries not expressible by cyclic windows
   aligned to the packed output lanes (or requiring horizontal decimation). #}
{% macro gather(tag, src, lane, dest, count, first) %}
    SET LR7 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    {{adjust('LR7', lane - stride)}}
    {{adjust('LR6', dest)}}
    {{adjust('LR9', count - 1)}}
    SET LR8 CR0 ;;
    {{adjust('LR8', src)}}
    LD.MULT R0 LR8 {{cr.tmp}} ;;
gather_{{tag}}:
    MULT.EE LR7 CR1 0 LR0 {{full}} {{qo}} ; AGG.SUM.FIRST LR6 {{cr.full}}.H ; INC LR7 {{stride}} ; INC LR6 1 ; DEC LR9 1 ; BGE.S LR9 CR1 gather_{{tag}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    {% if op == 1 %}
    {{adjust('LR1', -out0_d2)}}
    INC LR12 128 ; SET LR2 CR0 ;;
    {% else %}
    DEC LR1 1 ; INC LR12 128 ; SET LR2 CR0 ;;
    {% endif %}
    SET LR3 CR0 ;;
    {% if padding %}DEC LR3 {{padding}} ;;{% endif %}
    {% for i in range(padding) %}SUB LR2 LR2 {{cr.pitch}} ;;{% endfor %}
row:
    SET LR5 CR0 ;;
group:
    {% if direct %}
    {% for r in range(op) %}
        {% for c in range(1) %}
            {% set start = [r*128, c*out0_d3] | max %}
            {% set end = [(r+1)*128, (c+1)*out0_d3] | min %}
            {% if end > start %}
            {{block('d' ~ r ~ '_' ~ c, r*128 - c*out0_d3, r+c, start == r*128)}}
            {% if end == (c+1)*out0_d3 %}ADD LR5 LR5 {{cr.ciend}} ;;{% endif %}
            {% endif %}
        {% endfor %}
        {{store()}}
    {% endfor %}
    {% else %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
stage_channel:
    {% for b in range(sp) %}
        {{block('s' ~ b, b*128, b, true)}}
        ACTIVATE.QUANTIZE identity {{full}} {{qo}} {{cr.tmp}} LR4 ; INC LR4 1 ;;
    {% endfor %}
    ADD LR5 LR5 {{cr.ciend}} ; SET LR11 CR0 ;;
    INC LR11 {{sp-1}} ;;
    BLT.S LR4 LR11 stage_channel ;;
    SET LR11 CR0 ;;
    INC LR11 {{sp}} ; LD.MASK LR11 {{cr.masks}} ;;
    {% for r in range(op) %}
        {# Zero the padding before the per-lane overwrites. #}
        MULT.EE LR0 CR0 0 LR0 {{full}} {{qo}} ; ACC.ADD.FIRST ;;
        {% for c in range(1) %}
            {% for b in range(sp) %}
                {% set start = [r*128, c*out0_d3 + (b*128 + stride-1)//stride] | max %}
                {% set end = [(r+1)*128, (c+1)*out0_d3, c*out0_d3 + ((b+1)*128 + stride-1)//stride] | min %}
                {% if end > start %}
                {{gather(r ~ '_' ~ c ~ '_' ~ b, c*sp + b, (start-c*out0_d3)*stride-b*128 + (3 if packed else 0), start-r*128-1, end-start, start == r*128)}}
                {% endif %}
            {% endfor %}
        {% endfor %}
        {{store()}}
    {% endfor %}
    {% endif %}
    BLT.S LR5 {{cr.wr}} group ;;
    {% if op == 1 %}
    SET LR11 CR0 ;;
    {{adjust('LR11', ((out0_d1 + 3) // 4 * 4))}}
rewind_output:
    {{adjust('LR1', -out0_d2)}}
    DEC LR11 1 ; BNE LR11 CR1 rewind_output ;;
    INC LR1 1 ;;
    {% endif %}
    {% for i in range(stride) %}ADD LR2 LR2 {{cr.pitch}} ;;{% endfor %}
    INC LR3 {{stride}} ; BLT.S LR3 {{cr.yend}} row ;;
    HALT ;;
