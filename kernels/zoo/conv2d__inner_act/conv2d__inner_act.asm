{# Keep the split coefficients and accumulate directly into spatial lanes. #}
{% set ip = (in0_d3 + 127) // 128 %}
{% set op = (4*out0_d3 + 127) // 128 %}
{% set sp = ((out0_d3 - 1)*stride + 128) // 128 %}
{% set kc = 128 // kw %}
{% set compact = cin % 128 == 0 %}
{% set direct = stride == 1 and out0_d3 % 16 == 0 and out0_d3 <= 320 and kw <= 3 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}

{% macro adjust(reg, amount) %}
{% for i in range(0, amount|abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{reg}} {{[255, amount|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}

{% macro window(left, right) %}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ;;
    {% if left %}
    SUB LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    {% endif %}
    {% if right %}
    ADD LR11 LR9 CR1 ; ADD LR14 LR12 LR12 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    {% endif %}
{% endmacro %}

{% macro compact_product(x, advance, continuation) %}
    MULT.RC.VE LR14 LR15 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; ADD LR11 LR15 LR12 {% if advance %}; ADD LR9 LR9 {{cr.steps}}.H{% endif %} ;;
    MULT.RC.VE LR14 LR11 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR15 1 {{continuation}} ;;
{% endmacro %}

{% macro block(tag, origin, mi, first) %}
    {% set b = [0, origin // 128]|max %}
    {% set shift = origin - 128*b - padding %}
    {% set left = b > 0 and shift < 0 %}
    {% set right = b + 1 < ip and shift + kw > 1 %}
    SET LR11 CR0 ; SET LR8 LR5 ; SET LR6 LR3 ;;
    {% if not padding %}SET LR6 CR0 ;; DEC LR6 1 ;;{% endif %}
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
    {% if compact %}
    SET LR13 CR0 ;;
    INC LR13 {{126 if not left and not right else 127}} ;;
    {% for x in range(kw) %}
    {% if not loop.first %}SET LR9 LR7 ;;{% if b %}INC LR9 {{b}} ;;{% endif %}{% endif %}
cx_{{tag}}_{{x}}:
    LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ; SET LR15 CR0 ;;
    LD.MULT R1 LR8 {{cr.weights}} ; INC LR8 1 ;;
    {% if not left and not right %}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ; SET LR14 LR12 ;;
    {{adjust('LR14', shift+x)}}
ci_{{tag}}_{{x}}:
    {{compact_product(x, true, '; LD.MULT.CYCLIC LR9 ' ~ cr.in0 ~ ' LR12 ; BLT.S LR15 LR13 ci_' ~ tag ~ '_' ~ x)}}
    {{compact_product(x, false, '; ADD LR9 LR9 ' ~ cr.steps ~ '.H')}}
    {% else %}
ci_{{tag}}_{{x}}:
    {{window(left, right)}}
    SET LR14 LR12 ;;
    {{adjust('LR14', shift+x)}}
    {{compact_product(x, false, '; ADD LR9 LR9 ' ~ cr.steps ~ '.H ; BLT.S LR15 LR13 ci_' ~ tag ~ '_' ~ x)}}
    {% endif %}
    {% set remain = (kw-x-1)*(cin//128)*2 %}
    {% if cin > 128 %}
    SET LR11 LR10 ;;
    {{adjust('LR11', -remain)}}
    BLT.S LR8 LR11 cx_{{tag}}_{{x}} ;;
    {% endif %}
    {% endfor %}
    {% else %}
coeff_{{tag}}:
    LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ; SET LR13 CR0 ;;
    LD.MULT R1 LR8 {{cr.weights}} ; INC LR8 1 ; SET LR15 CR0 ;;
    INC LR13 {{[cin,kc]|min * kw-1}} ; DEC LR15 1 ;;
    {% if cin > kc and cin % kc %}
    BLT.S LR8 LR10 ic_{{tag}} ;;
    DEC LR13 {{(kc-cin%kc)*kw}} ;;
    {% endif %}
ic_{{tag}}:
    {{window(left, right)}}
    SET LR14 LR12 ;;
    {{adjust('LR14', shift-1)}}
    {% for x in range(kw) %}
    MULT.RC.VE LR14 LR15 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR14 1 ; INC LR15 1 ;;
    MULT.RC.VE LR14 LR11 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; ADD LR11 LR15 LR12 {% if loop.last %}; ADD LR9 LR9 {{cr.steps}}.H ; BLT.S LR15 LR13 ic_{{tag}}{% endif %} ;;
    {% endfor %}
    BLT.S LR8 LR10 coeff_{{tag}} ;;
    {% endif %}
    {% if padding %}
    B next_{{tag}} ;;
skip_{{tag}}:
    SET LR8 LR10 ;;
    {% endif %}
next_{{tag}}:
    {% if padding %}
    INC LR6 1 ; ADD LR7 LR7 {{cr.steps}}.L ; ADD LR11 LR3 CR1 ;;
    {% if kh > 1 %}INC LR11 {{kh-1}} ;;{% endif %}
    BLT.S LR6 LR11 ky_{{tag}} ;;
    {% else %}
    ADD LR7 LR7 {{cr.steps}}.L ; INC LR6 1 ; BLT.S LR6 {{cr.height}} ky_{{tag}} ;;
    {% endif %}
{% endmacro %}

{% macro store() %}
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}

{% macro gather(tag, src, lane, dest, count) %}
    SET LR7 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    {{adjust('LR7', lane-stride)}}
    {{adjust('LR6', dest-1)}}
    {{adjust('LR9', count-1)}}
    SET LR8 CR0 ;;
    {{adjust('LR8', src)}}
    LD.MULT R0 LR8 {{cr.tmp}} ;;
gather_{{tag}}:
    MULT.EE LR7 CR1 0 LR0 {{full}} {{qo}} ; AGG.SUM.FIRST LR6 {{cr.full}}.H ; INC LR7 {{stride}} ; INC LR6 1 ; DEC LR9 1 ; BGE.S LR9 CR1 gather_{{tag}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ; INC LR12 128 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    {% if padding %}DEC LR3 {{padding}} ;;{% endif %}
    {% for i in range(padding) %}SUB LR2 LR2 {{cr.steps}}.L ;;{% endfor %}
row:
    SET LR5 CR0 ;;
group:
    {% if direct %}
    {% for r in range(op) %}
        {% for c in range(4) %}
            {% set start = [r*128, c*out0_d3]|max %}
            {% set end = [(r+1)*128, (c+1)*out0_d3]|min %}
            {% if end > start %}
            {{block('d' ~ r ~ '_' ~ c, r*128-c*out0_d3, r+c, start == r*128)}}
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
    INC LR11 {{4*sp-1}} ;;
    BLT.S LR4 LR11 stage_channel ;;
    SET LR11 CR0 ;;
    INC LR11 {{sp}} ; LD.MASK LR11 {{cr.masks}} ;;
    {% for r in range(op) %}
        MULT.EE LR0 CR0 0 LR0 {{full}} {{qo}} ; ACC.ADD.FIRST ;;
        {% for c in range(4) %}
            {% for b in range(sp) %}
                {% set start = [r*128, c*out0_d3 + (b*128+stride-1)//stride]|max %}
                {% set end = [(r+1)*128, (c+1)*out0_d3, c*out0_d3 + ((b+1)*128+stride-1)//stride]|min %}
                {% if end > start %}
                {{gather(r ~ '_' ~ c ~ '_' ~ b, c*sp+b, (start-c*out0_d3)*stride-b*128, start-r*128, end-start)}}
                {% endif %}
            {% endfor %}
        {% endfor %}
        {{store()}}
    {% endfor %}
    {% endif %}
    BLT.S LR5 {{cr.wr}} group ;;
    {% for i in range(stride) %}ADD LR2 LR2 {{cr.steps}}.L ;;{% endfor %}
    INC LR3 {{stride}} ; BLT.S LR3 {{cr.yend}} row ;;
    HALT ;;
