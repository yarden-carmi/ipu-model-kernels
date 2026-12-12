{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.sizes ~ '.L' %}
{% set digits = 3 if stride == 2 and cin > groups else 2 %}
{% set pitch = (in0_d2 + 127) // 128 %}
{% set lead = (kh-1)//2-padding if kh-1-padding > 3 else 0 %}
{% set center = padding + lead %}
{% set span = ((out0_d2-1)*stride+lead+128)//128 %}
{% set slots = 4*span %}
{% macro shift(r, n) %}
{% if n %}{{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ n|abs }} ;;{% endif %}
{% endmacro %}
{% macro bias() %}
    SET LR10 LR3 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 7 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 7 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ;;
{% endmacro %}
{# The seed scanline loop, with H on the lanes. A second slab uses the
   same tap loop, with its neighboring slab in the cyclic wrap slot. #}
{% macro scan(j) %}
    SET LR11 CR0 ;;
    INC LR11 {{ span+j }} ; LD.MASK LR11 {{ cr.mask_config }} ;;
    {{ bias() }}
    SET LR11 CR0 ;;
    {% if j %}INC LR11 {{ j }} ;{% endif %} LD.MASK LR11 {{ cr.mask_config }} ;;
    ADD LR8 LR4 LR5 ;;
{% if pitch == 2 %}ADD LR8 LR8 LR5 ;;{% endif %}
{% if j %}INC LR8 {{ j }} ;;{% endif %}
input_channel_{{ j }}:
    SET LR7 LR5 ; SET LR9 LR8 ; SET LR14 LR5 ;;
    {{ shift('LR14', kw-1) }}
kernel_column_{{ j }}:
    BLT.S LR7 CR0 skip_column_{{ j }} ;;
    BGE.S LR7 {{ cr.limits }}.L skip_column_{{ j }} ;;
    SET LR11 CR0 ; SET LR12 CR0 {% if j < pitch %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0{% endif %} ;;
{% if j and center %}
    DEC LR9 1 ; INC LR11 192 ;;
    INC LR11 192 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ;;
    SET LR11 CR0 ; INC LR9 1 ;;
{% endif %}
{% if j + 1 < pitch and kh - 1 > center %}
    INC LR9 1 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ;;
    DEC LR9 1 ; SET LR11 CR0 ;;
{% endif %}
    {{ shift('LR11', -center) }}
    LD.MULT R0 LR10 {{ cr.weights }} ;;
{% for d in range(digits) %}
{% if d %}
    SET LR11 CR0 ; SET LR12 CR0 ;;
    {{ shift('LR11', -center) }}
{% endif %}
{% for y in range(kh) %}
    MULT.RC.VE LR11 LR12 {{ y }} LR0 {{ full }} {{ qi }} ; ACC.ADD {% if not loop.first %}; INC LR11 1 ; INC LR12 16{% endif %} {% if loop.last %}; INC LR10 1 {% if d+1 < digits %}; LD.MULT R0 LR10 {{ cr.weights }}{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
    B next_column_{{ j }} ;;
skip_column_{{ j }}:
    INC LR10 {{ digits }} ;;
next_column_{{ j }}:
    INC LR7 1 ; INC LR9 {{ pitch }} ; BLT.S LR7 LR14 kernel_column_{{ j }} ;;
    ADD LR8 LR8 {{ cr.plane_rows }} ;;
    SUB LR9 LR8 LR5 ;;
{% if pitch == 2 %}SUB LR9 LR9 LR5 ;;{% endif %}
{% if j %}DEC LR9 {{ j }} ;;{% endif %}
    BLT.S LR9 LR6 input_channel_{{ j }} ;;
    SET LR11 CR0 ;;
    INC LR11 {{ span+j }} ; LD.MASK LR11 {{ cr.mask_config }} ;;
    MULT.EE LR0 CR0 7 LR0 {{ full }} {{ qi }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.scan }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.scan }} LR0 ; SET LR10 LR15 ;;
    MULT.RC.VE LR0 CR1 7 LR0 {{ full }} {{ qo }} ; ACC.SUB ; INC LR10 {{ slots }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scan }} LR10 ;;
    INC LR15 1 ;;
{% endmacro %}

{# Pack four consecutive columns into physical rows, one eight-lane move
   per word. Slabs in scan retain the stride-2 lane positions. #}
{% macro pack_row(row, residual) %}
    {% set suffix = 'lo' if residual else 'hi' %}
    {% set q = qi if residual else qo %}
    MULT.EE LR0 CR0 1 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    {% for col in range(4) %}
    {% for j in range(span) %}
        {% set start = col*out0_d2 + (128*j-lead+stride-1)//stride %}
        {% set phase = (lead-128*j)%stride %}
        {% set lo = [row*128, start,col*out0_d2]|max %}
        {% set hi = [(row+1)*128, (col+1)*out0_d2, start+128//stride]|min %}
        {% if lo < hi %}
    SET LR10 CR0 ;;
    {% if col*span+j %}INC LR10 {{ col*span+j }} ;;{% endif %}
    BGE.S LR10 LR15 pack_end_{{ row }}_{{ suffix }} {% if not residual %}; LD.MULT.CYCLIC LR10 {{ cr.scan }} LR0{% endif %} ;;
    {% if residual %}INC LR10 {{ slots }} ; LD.MULT.CYCLIC LR10 {{ cr.scan }} LR0 ;;{% endif %}
        {% set blocks = (hi-lo)//8 %}
        {% set repeat = blocks >= 4 %}
        {% for x in range(lo,hi,8) if not repeat or x == lo or x == lo + 8 or hi-x < 8 %}
            {% set count = [8, hi-x]|min %}
            {% if loop.first %}
    {# LR15 holds the scan count; temporarily save it in LR11. #}
    SET LR11 LR15 ; SET LR15 {{ cr.lane_config }} ; SET LR13 {{ cr.lane_config }} ;;
    ADDBI LRD14 4 ; ADDBI LRD12 4 ;;
    SET LR12 {{ cr.lane_config }} ; SET LR14 {{ cr.lane_config }} ;;
    {% if stride == 2 %}ADD LR12 LR12 LR12 ; ADD LR13 LR13 LR13 ;;{% endif %}
    {% if count < 8 %}ADDBI LRD12 {{ ((x-start)*stride+phase+256-(8-count)*stride)%256 }} ; ADDBI LRD14 {{ (x-row*128+256-(8-count))%256 }} ;;
    {% else %}ADDBI LRD12 {{ (x-start)*stride+phase }} ; ADDBI LRD14 {{ x-row*128 }} ;;{% endif %}
    {% if repeat %}SET LR10 CR0 ;;{% endif %}
            {% elif repeat and x == lo + 8 %}
    INC LR10 {{ blocks-1 }} ;;
reshape_{{ row }}_{{ col }}_{{ j }}_{{ suffix }}:
            {% elif count < 8 %}
    ADDBI LRD12 {{ count*stride }} ; ADDBI LRD14 {{ count }} ;;
            {% endif %}
    MULT.RC.VE LR0 CR1 7 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD12 LRD14 {{ 8-count }} {% if not loop.first and count == 8 %}; ADDBI LRD12 {{ 8*stride }} ; ADDBI LRD14 8{% endif %} {% if repeat and x == lo + 8 %}; DEC LR10 1 ; BGT.S LR10 CR1 reshape_{{ row }}_{{ col }}_{{ j }}_{{ suffix }}{% endif %} ;;
        {% endfor %}
    SET LR15 LR11 ;;
        {% endif %}
    {% endfor %}
    {% endfor %}
pack_end_{{ row }}_{{ suffix }}:
    SET LR10 CR0 ;;
    {% if residual %}
    INC LR10 {{ 2*slots }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scan }} LR10 ;;
    {% else %}
    INC LR10 {{ 2*slots }} ; LD.MULT.CYCLIC LR10 {{ cr.scan }} LR0 ;;
    MULT.RC.VE LR0 CR1 7 LR0 {{ full }} {{ qi }} ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.sizes }}.{{ 'H' if row == (4*out0_d2-1)//128 else 'L' }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 {{ cr.group_rows }} ;;
    DEC LR1 1 ;;
channel:
    SET LR5 CR0 ;;
    {{ shift('LR5', -padding) }}
column_group:
    SET LR15 CR0 ;;
scanline:
{% for j in range(span) %}{{ scan(j) }}{% endfor %}
    INC LR5 {{ stride }} ;;
    BGE.S LR5 {{ cr.limits }}.H pack_group ;;
    SET LR7 CR0 ;;
    INC LR7 {{ 4*span }} ;;
    BLT.S LR15 LR7 scanline ;;
pack_group:
    SET LR10 CR0 ;;
    INC LR10 {{ 2*span }} ; LD.MASK LR10 {{ cr.mask_config }} ;;
{% for row in range((4*out0_d2+127)//128) %}{{ pack_row(row, true) }}{{ pack_row(row, false) }}{% endfor %}
    BLT.S LR5 {{ cr.limits }}.H column_group ;;
    ADD LR3 LR3 {{ cr.channel_steps }}.L ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channel_steps }}.H channel_continue ;;
    SET LR4 LR6 ; ADD LR6 LR6 {{ cr.group_rows }} ; SET LR2 CR0 ;;
channel_continue:
    BLT.S LR1 {{ cr.total_rows }} channel ;;
    HALT ;;
