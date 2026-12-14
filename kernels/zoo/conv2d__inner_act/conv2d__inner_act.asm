{# Keep width on the convolution lanes; repack one output scanline at a time. #}
{% set ip = (in0_d3 + 127) // 128 %}
{% set sp = ((out0_d3 - 1) * stride + 128) // 128 %}
{% set kc = 127 // kw %}
{% set depthwise = cin == cout and cout == groups %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}

{% macro adjust(reg, amount) %}
{% for i in range(0, amount | abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ [255, (amount | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}

{% macro products(tag, single=false) %}
    {% for x in range(kw) %}
    MULT.RC.VE LR14 LR15 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR14 1 ; INC LR15 1 ;;
    MULT.RC.VE LR14 LR11 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; ADD LR11 LR15 LR12{% if loop.last and not single %} ; ADD LR9 LR9 {{cr.pitch}}.H ; BLT.S LR15 LR13 ic_{{tag}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{# Stream the next channel into the left slot on the last residual product.
   The final channel branches around that load, staying inside the input. #}
{% macro streamed(tag, right) %}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ; INC LR13 {{cin * kw - 2}} ; DEC LR15 1 ;;
stream_{{tag}}:
    {% for x in range(kw) %}
    MULT.RC.VE {{'LR12' if loop.first else 'LR14'}} LR15 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD{% if x == 1 %} ; ADD LR14 LR12 CR1{% elif x > 1 %} ; INC LR14 1{% endif %} ; INC LR15 1{% if loop.first and right %} ; ADD LR10 LR9 CR1 ; ADD LR14 LR12 LR12 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR14{% endif %}{% if loop.last %} ; BGE.S LR15 LR13 stream_tail_{{tag}}{% endif %} ;;
    {% if loop.last %}
    MULT.RC.VE LR14 LR11 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; ADD LR11 LR15 LR12 ; ADD LR9 LR9 {{cr.pitch}}.H ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ; B stream_{{tag}} ;;
    {% else %}
    MULT.RC.VE {{'LR12' if loop.first else 'LR14'}} LR11 {{x}} LR0 {{full}} {{qi}} ; ACC.ADD ; ADD LR11 LR15 LR12 ;;
    {% endif %}
    {% endfor %}
stream_tail_{{tag}}:
    MULT.RC.VE LR14 LR11 {{kw - 1}} LR0 {{full}} {{qi}} ; ACC.ADD ; ADD LR11 LR15 LR12 ;;
{% endmacro %}

{# One segment of a packed row, or one aligned block for the repacker.
   As in the seed, keep two coefficient digits and skip padded tap rows. #}
{% macro block(tag, origin, mi) %}
    {% set b = [0, origin // 128] | max %}
    {% set shift = origin - 128 * b %}
    {% set left = b > 0 and shift < padding %}
    {% set right = b + 1 < ip and shift + kw - padding > 1 %}
    {% set stream = not padding and kw == 3 and cin <= kc %}
    SET LR11 CR0 ; SET LR8 LR5 ; SET LR6 LR3 ;;
    {% if mi %}INC LR11 {{mi}} ;;{% endif %}
    LD.MASK LR11 {{cr.masks}} ; SET LR7 LR2 ; DEC LR8 1 ;;
    {% if bias %}
    SET LR13 CR0 ;;
    LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ; INC LR13 127 ;;
    MULT.EE LR13 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ;;
    MULT.EE LR13 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD ; DEC LR8 2 ;;
    {% else %}
    MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
    {% endif %}
ky_{{tag}}:
    ADD LR10 LR8 {{cr.kyend}}.L ; SET LR9 LR7 ;;
    BLT.S LR6 CR0 skip_{{tag}} ;;
    BGE.S LR6 {{cr.height}}.L skip_{{tag}} ;;
    {% if b %}INC LR9 {{b}} ;;{% endif %}
coeff_{{tag}}:
    LD.MULT R0 LR8 {{cr.weights}} ; INC LR8 1 ; SET LR13 CR0 ;;
    LD.MULT R1 LR8 {{cr.weights}} ; INC LR8 1 ; SET LR15 CR0 ;;
    {% if depthwise %}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ; DEC LR15 1 ;;
    {% if left %}
    SUB LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    {% endif %}
    {% if right %}
    ADD LR11 LR9 CR1 ; ADD LR14 LR12 LR12 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    {% endif %}
    SET LR14 LR12 ;;
    {{adjust('LR14', shift - padding - 1)}}
    {{products(tag, true)}}
    {% elif stream %}
    {{streamed(tag, right)}}
    {% else %}
    {% if cin > kc and cin % kc %}
    INC LR13 {{kc*kw-1}} ; BLT.S LR8 LR10 start_{{tag}} ;;
    DEC LR13 {{(kc-cin%kc)*kw}} ;;
start_{{tag}}:
    {% else %}
    INC LR13 {{[cin,kc]|min * kw-1}} ;;
    {% endif %}
    DEC LR15 1 ;;
ic_{{tag}}:
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR12 ;;
    {% if left %}
    SUB LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    {% endif %}
    {% if right %}
    ADD LR11 LR9 CR1 ; ADD LR14 LR12 LR12 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    {% endif %}
    SET LR14 LR12 ;;
    {{adjust('LR14', shift - padding - 1)}}
    {{products(tag)}}
    BLT.S LR8 LR10 coeff_{{tag}} ;;
    {% endif %}
    B next_{{tag}} ;;
skip_{{tag}}:
    SET LR8 LR10 ;;
next_{{tag}}:
    INC LR6 1 ; ADD LR7 LR7 {{cr.pitch}}.L ; ADD LR11 LR3 CR1 ;;
    {% if kh > 1 %}INC LR11 {{kh - 1}} ;;{% endif %}
    BLT.S LR6 LR11 ky_{{tag}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
    {% if padding %}DEC LR3 {{padding}} ;;{% endif %}
    {% for i in range(padding) %}SUB LR2 LR2 {{cr.pitch}}.L ;;{% endfor %}
tile:
    SET LR4 LR1 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR5 CR0 ;;
channel:
    {% for b in range(sp) %}
        {{block('s' ~ b, b*128, b)}}
        ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.tmp}} LR4 ; INC LR4 1 ;;
    {% endfor %}
    {% if depthwise %}
    INC LR5 {{2*kh}} ; ADD LR2 LR2 {{cr.pitch}}.H ;;
    BLT.S LR5 {{cr.wr}} channel ;;
    SUB LR2 LR2 {{cr.channel_step}} ;;
    {% else %}
    ADD LR5 LR5 {{cr.channel_step}} ;;
    BLT.S LR5 {{cr.wr}} channel ;;
    {% endif %}
    SET LR1 LR4 ;;
    {% for i in range(stride) %}ADD LR2 LR2 {{cr.pitch}}.L ;;{% endfor %}
    INC LR3 {{stride}} ;;
    BLT.S LR3 {{cr.yend}}.L tile ;;
    {# Gather the scanlines in the consumer's width-major, eight-row order. #}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; DEC LR1 1 ;;
    SET LR11 CR0 ;;
    INC LR11 {{sp}} ;;
    LD.MASK LR11 {{cr.masks}} ;;
    SET LR10 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR10 127 ; INC LR13 8 ;;
    {{adjust('LR15', out0_d2)}}
gather_x:
    SET LR5 CR0 ; SET LR6 LR3 ;;
gather_group:
    SET LR9 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    DEC LR9 1 ; INC LR14 {{(8*cout+127)//128}} ;;
    MULT.EE LR0 CR0 0 LR0 {{full}} {{qo}} ; ACC.ADD.FIRST ;;
gather_y:
    SET LR7 LR6 ; SET LR8 {{cr.yend}}.H ;;
    {% if cout <= 32 and 128 % cout == 0 %}
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    {% for c in range(cout) %}
    MULT.EE LR2 CR1 0 LR0 {{full}} {{qo}} ; AGG.SUM.FIRST LR9 {{cr.height}}.H ; INC LR9 1{% if not loop.last %} ; INC LR7 {{sp}} ; LD.MULT R0 LR7 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
    {% else %}
gather_c:
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.EE LR2 CR1 0 LR0 {{full}} {{qo}} ; AGG.SUM.FIRST LR9 {{cr.height}}.H ; INC LR9 1 ; DEC LR8 1 ; INC LR7 {{sp}} ;;
    {% endif %}
    BLT.S LR9 LR10 gather_more ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR14 1 ;;
    SET LR9 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{full}} {{qo}} ; ACC.ADD.FIRST ; DEC LR9 1 ;;
gather_more:
    {% if not (cout <= 32 and 128 % cout == 0) %}
    BGE.S LR8 CR1 gather_c ;;
    {% endif %}
    {{adjust('LR6', cout * sp)}}
    INC LR5 1 ; INC LR11 1 ;;
    BGE.S LR5 LR15 gather_group_end ;;
    BLT.S LR11 LR13 gather_y ;;
gather_group_end:
    BLT.S LR9 CR0 gather_pad ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.kyend}}.H {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR14 1 ;;
gather_pad:
    BLT.S LR14 CR1 gather_group_done ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR14 1 ; B gather_pad ;;
gather_group_done:
    BLT.S LR5 LR15 gather_group ;;
    INC LR2 {{stride}} ; INC LR4 1 ;;
    BGE.S LR10 LR2 gather_x_check ;;
    SET LR2 CR0 ; INC LR3 1 ;;
gather_x_check:
    {{adjust('LR4', -out0_d3)}}
    BLT.S LR4 CR0 gather_x_more ;;
    HALT ;;
gather_x_more:
    {{adjust('LR4', out0_d3)}}
    B gather_x ;;
