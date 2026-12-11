{% set ip = [1,128 // in0_d3]|max %}
{% set op = [1,128 // out0_d3]|max %}
{% set pitch = (in0_d3 + 127)//128 %}
{% set plane = ((in0_d2+ip-1)//ip)*pitch %}
{% set ni = cin//groups %}
{% set no = cout//groups %}
{% set sweep = out0_d3 <= 128 and pitch <= 2 %}
{% set tap_sweep = cin == groups == cout and pitch == 1 and w <= 32 and sweep %}
{% set short_sweep = tap_sweep and stride == 2 and out0_d3 <= 8 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_dot ~ '.H' %}
{% set one = cr.ds_dot ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{# The wider depthwise rows need fewer LUT sweep samples.
   Keep the sample count in sync with the ramp and averaging weights in fold(). #}
{% set ns = ((64 if stride == 2 else (512 if cin == 144 else 1024)) if tap_sweep and w > 7 else (4096 if in0_d3 <= 7 else 2048)) if cin == groups == cout else 16 %}
{% macro shift(r,n) %}
{% for a in range(0,n|abs,255) %}
    {{ 'INC' if n>0 else 'DEC' }} {{r}} {{[255,(n|abs)-a]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds, tag) %}
    SET LR15 CR0 ; SET LR13 CR1 ; SET LR11 CR0 ;;
    LD.MULT R1 LR13 {{cr.weights}} ;;
    INC LR15 128 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR15 CR1 0 LR0 {{full}} {{q}} ; ACC.MAX ; INC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR14 CR0 ;;
    INC LR13 1 ; MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR11 ;;
    {{shift('LR14',ns-2)}}
sample_{{tag}}:
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR11 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR11 ; BLT.S LR11 LR14 sample_{{tag}} ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR11 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{oq}} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.samples}} LR0 ;;
sum_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{oq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.samples}} LR0 ; BLT.S LR11 LR14 sum_{{tag}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{oq}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro dot() %}
    MULT.RC.VE LR13 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ; INC LR13 128 ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ; INC LR13 128 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR1 ; SET LR15 CR0 ; DEC LR1 1 ;;
    DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
    INC LR6 5 ;;
channel:
    SET LR2 CR0 ; SET LR3 CR0 ;;
packed_row:
    SET LR4 CR0 ; SET LR8 LR6 ;;
{% for d in range(3) %}
    LD.MULT R0 LR8 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR8 1 ;;
{% endfor %}
pixel:
    SET LR7 LR5 ; SET LR8 LR6 ;;
input_channel:
    SET LR13 CR0 ; SET LR9 LR2 ; SET LR10 CR0 ;;
    {% if padding %}DEC LR9 {{padding}} ;{% endif %} INC LR10 14 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR13 ;;
    INC LR13 128 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR13 ;;
    INC LR13 128 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR13 ;;
    INC LR8 1 ;;
kernel_y:
    {% if padding %}BLT.S LR9 CR0 next_y ;;{% endif %}
    BGE.S LR9 {{cr.hw}}.L next_y ;;
    SET LR11 LR7 ; SET LR12 LR9 ;;
{% if ip > 1 %}
    SET LR14 CR0 ;; {{shift('LR14',ip)}}
    BLT.S LR12 LR14 slot_found ;;
input_slot:
    SUB LR12 LR12 LR14 ; INC LR11 1 ;;
    BGE.S LR12 LR14 input_slot ;;
slot_found:
    SET LR14 LR12 ; SET LR12 CR0 ;;
{% for bit in range(8) %}
    {% if (in0_d3 // (2**bit)) % 2 %}ADD LR12 LR12 LR14 ;;{% endif %}
    {% if 2**(bit+1) <= in0_d3 %}ADD LR14 LR14 LR14 ;;{% endif %}
{% endfor %}
{% else %}
{% for bit in range(6) %}
    {% if (pitch // (2**bit)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if 2**(bit+1) <= pitch %}ADD LR12 LR12 LR12 ;;{% endif %}
{% endfor %}
    SET LR12 CR0 ;;
{% endif %}
{% if tap_sweep %}
    {# Keep the packed input row resident. Each tap has a contiguous run of
       valid output columns, with no per-pixel boundary checks. #}
    LD.MULT R0 LR11 {{cr.in0}} ; SET LR13 LR10 ; SET LR15 LR10 ; SET LR3 LR10 ;;
    INC LR15 128 ; INC LR3 255 ;;
    INC LR3 1 ;;
{% if short_sweep %}
    {# Walk the valid (tap, column) pairs with no inner branches. The
       pointer changes ride on the three residual products. #}
    {% set pairs = namespace(items=[]) %}
    {% for x in range(kw) %}
        {% for col in range(out0_d3) %}
            {% set lane = col * stride + x - padding %}
            {% if 0 <= lane < w %}
                {% set pairs.items = pairs.items + [(x,col,lane)] %}
            {% endif %}
        {% endfor %}
    {% endfor %}
    {% macro step(r, d) %}{% if d %} ; {{ 'INC' if d > 0 else 'DEC' }} {{r}} {{d|abs}}{% endif %}{% endmacro %}
    {% if pairs.items %}
    SET LR11 LR4 ;;
    {% for chunk in pairs.items|batch(8) %}
    {% set base = loop.index0 * 8 %}
    {% for x,col,lane in chunk %}
    {% set i = base + loop.index0 %}
    {% set px,pc,pl = pairs.items[i-1] if i else (0,0,0) %}
    MULT.RC.VE LR13 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}}{{step('LR4',col-pc)}}{{step('LR13',x-px)}}{{step('LR12',lane-pl)}} ;;
    MULT.RC.VE LR15 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}}{{step('LR15',x-px)}} ;;
    MULT.RC.VE LR3 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}}{{step('LR3',x-px)}} ;;
    {% endfor %}
    {% endfor %}
    SET LR4 LR11 ;;
    {% endif %}
{% else %}
{% for x in range(kw) %}
    {% set dx = x-padding %}
    {% set lo = [0, (stride-1-dx)//stride]|max %}
    {% set hi = [out0_d3, (w-1-dx)//stride+1]|min %}
    {% if hi > lo %}
    SET LR14 LR4 ;;
    {{shift('LR14',hi-1)}}
    {{shift('LR4',lo-1)}}
    {{shift('LR12',(lo-1)*stride+dx)}}
tap_columns_{{x}}:
    MULT.RC.VE LR13 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ; INC LR4 1 ; INC LR12 {{stride}} ;;
    MULT.RC.VE LR15 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ;;
    MULT.RC.VE LR3 LR12 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ; BLT.S LR4 LR14 tap_columns_{{x}} ;;
    {{shift('LR4',1-hi)}}
    {{shift('LR12',(1-hi)*stride-dx)}}
    {% endif %}
    {% if not loop.last %}INC LR13 1 ; INC LR15 1 ; INC LR3 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% else %}
{% if sweep %}
    SET LR3 CR0 ; LD.MULT R0 LR11 {{cr.in0}} ;;
    {% if pitch == 2 %}INC LR11 1 ; LD.MULT R1 LR11 {{cr.in0}} ;;{% endif %}
    {% if padding %}DEC LR12 {{padding}} ;;{% endif %}
kernel_x:
{% else %}
    ADD LR12 LR12 LR3 ;;
    {% if padding %}DEC LR12 {{padding}} ;;{% endif %}
{% if pitch > 1 %}
    SET LR15 CR0 ;; INC LR15 128 ;;
    BLT.S LR12 LR15 input_chunk_found ;;
input_chunk:
    DEC LR12 128 ; INC LR11 1 ;;
    BGE.S LR12 LR15 input_chunk ;;
input_chunk_found:
{% endif %}
{% if pitch == 1 %}LD.MULT R0 LR11 {{cr.in0}} ;;{% endif %}
{% endif %}
{% for x in range(kw) %}
    {% set dx = x-padding %}
    {% if dx < 0 or (out0_d3-1)*stride+dx >= w %}
    SET LR14 LR3 ;; {{shift('LR14',dx)}}
    {% if dx < 0 %}BLT.S LR14 CR0 skip_x{{x}} ;;{% endif %}
    {% if (out0_d3-1)*stride+dx >= w %}BGE.S LR14 {{cr.hw}}.H skip_x{{x}} ;;{% endif %}
    {% endif %}
    {% if pitch > 1 and not sweep %}LD.MULT R0 LR11 {{cr.in0}} ;;{% endif %}
    SET LR13 LR10 ;;
    {% if x %}INC LR13 {{x}} ;;{% endif %}
    {{dot()}}
    {% if not loop.last %}
skip_x{{x}}:
    INC LR12 1 ;;
    {% if pitch > 1 and not sweep %}
    BLT.S LR12 LR15 next_x{{x}} ;;
    DEC LR12 128 ; INC LR11 1 ;;
next_x{{x}}:
    {% endif %}
    {% else %}
skip_x{{x}}:
    {% endif %}
{% endfor %}
{% if sweep %}
    INC LR3 {{stride}} ; INC LR4 1{% if kw-1 != stride %} ; {{'DEC' if kw-1>stride else 'INC'}} LR12 {{(kw-1-stride)|abs}}{% endif %} ;;
    BLT.S LR3 {{cr.xb}} kernel_x ;;
    DEC LR4 {{out0_d3}} ;;
{% else %}
    B next_y ;;
{% endif %}
{% endif %}
next_y:
    SET LR14 LR2 ; INC LR9 1 ; INC LR10 16 ;;
    {{shift('LR14',kh-padding)}}
    BLT.S LR9 LR14 kernel_y ;;
{% if ni > 1 %}
    SET LR14 LR6 ; ADD LR7 LR7 {{cr.plane}} ;;
    {{shift('LR14',3*ni)}}
    BLT.S LR8 LR14 input_channel ;;
{% endif %}
    {% if sweep %}
    INC LR4 {{out0_d3}} ;;
    {% else %}
    INC LR4 1 ; INC LR3 {{stride}} ;;
    BLT.S LR3 {{cr.xb}} more_x ;;
    {% endif %}
    SET LR3 CR0 ; INC LR2 {{stride}} ;;
    {% if out0_d3 > 128 %}B store_tail ;;{% endif %}
    {% if out0_d3 <= 128 and out0_d2 % op %}BGE.S LR2 {{cr.yb}} store_tail ;;{% endif %}
more_x:
{% if out0_d3 > 128 or op > 1 %}
    SET LR15 CR0 ;; INC LR15 {{[128,out0_d3*op]|min}} ;;
    BLT.S LR4 LR15 pixel ;;
{% else %}
    BNE LR3 CR0 pixel ;;
{% endif %}
store_full:
    {{store(cr.ds_row ~ '.L','full')}}
    B stored ;;
store_tail:
    {{store(cr.ds_row ~ '.H','tail')}}
stored:
    BLT.S LR2 {{cr.yb}} packed_row ;;
    {{shift('LR6',3*ni)}}
    BGE.S LR6 {{cr.weight_end}} done ;;
{% if groups > 1 %}
    {% if no != 1 %}
    SET LR15 LR6 ; SET LR14 CR0 ;;
    DEC LR15 6 ;;
    {{shift('LR14',3*ni*no)}}
group_remainder:
    SUB LR15 LR15 LR14 ;;
    BGE.S LR15 LR14 group_remainder ;;
    BNE LR15 CR0 channel ;;
    {% endif %}
    {% if ni == 1 %}ADD LR5 LR5 {{cr.plane}} ;;{% else %}{{shift('LR5',plane*ni)}}{% endif %}
{% endif %}
    B channel ;;
done:
    HALT ;;
