{# Each packed RHS row stays in the cyclic register for all its dots.
   AGG writes one output lane per word, with the next packed load on
   the last dot and the output store on the final dot of the tile. #}
{# For an upper-half query, keep the query in the cyclic register instead.
   Shift it for the lower RHS token; mask off the lower half for the upper
   token. This avoids requantizing either input. #}
{% macro dots(count, next_row=false, branch='', store='', odd=false) %}
{% for slot in range(count) %}
    {% if odd %}
    INC LR8 1 ; MULT.RC.VV {{ 'LR3' if slot == 0 else 'LR0' }} R0 {{1 if slot == 0 else 0}} LR0 {{cr.dsout}}.L {{cr.work_qf}}.L ; AGG.SUM.FIRST LR8 {{cr.dotds ~ '.L' if slot == 0 else cr.dsout ~ '.L'}}
    {% else %}
    {% if slot == 0 %}SET LR10 CR0 ;{% else %}INC LR10 {{ k }} ;{% endif %}
    INC LR8 1 ; MULT.RC.VV LR10 R0 {{1 if k == 64 else 0}} LR0 {{cr.dotds}}.L {{cr.work_qf}}.L ; AGG.SUM.FIRST LR8 {{cr.dotds}}.L
    {% endif %}
    {% if loop.last %}
        {% if next_row %}; INC LR6 1 ; {% if odd %}LD.MULT R0 LR6 {{cr.in1}}{% else %}LD.MULT.CYCLIC LR6 {{cr.in1}} LR0{% endif %} {{branch}}{% endif %}
        {% if store %}; INC LR12 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dsout}}.{{store}} {{cr.io_qf}}.L {{cr.out0}} LR12 {% endif %}
    {% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro tile(count, tag, half, odd) %}
    SET LR8 CR0 ; SET LR9 CR0 ; {% if odd %}LD.MULT R0 LR6 {{cr.in1}}{% else %}LD.MULT.CYCLIC LR6 {{cr.in1}} LR0{% endif %} ;;
    DEC LR8 1 {% if count > 2*pack %}; INC LR9 {{(count-1)//pack*pack-2}}{% endif %} ;;
{% if count > 2*pack %}
packed_{{tag}}:
    {{ dots(pack, true, '; BLT.S LR8 LR9 packed_' ~ tag, odd=odd) }}
{% elif count > pack %}
    {{ dots(pack, true, odd=odd) }}
{% endif %}
    {{ dots((count-1)%pack+1, store=half, odd=odd) }}
{% endmacro %}

{% macro tiles(tag, odd) %}
{% if n > 128 %}
tiles_{{tag}}:
    {{ tile(128, tag, 'L', odd) }}
    INC LR6 1 ; DEC LR7 1 ; BNE LR7 CR1 tiles_{{tag}} ;;
{% endif %}
    {{ tile((n-1)%128+1, tag ~ '_tail', 'H', odd) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR5 CR0 ; DEC LR12 1 ;;
{% if k == 64 %}
    {# e2 encodes 1 as 0x00 and -31/128 as 0xff at unit scale. #}
    SET LR8 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR8 1 ;{% endif %} LD.LUT {{i}} {{cr.lut_exp2}} LR8 ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{cr.dsout}}.L {{cr.work_qf}}.H ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE exp2 {{cr.dsout}}.L {{cr.work_qf}}.H {{cr.mask_row}} LR0 ;;
    LD.MULT R0 LR0 {{cr.mask_row}} ;;
    MULT.VE LR0 {{cr.mask_byte}} 0 LR0 {{cr.dsout}}.L {{cr.work_qf}}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.dsout}}.L {{cr.work_qf}}.H ; ACC.RESHAPE LRD10 LRD10 0 ;
    ACTIVATE.QUANTIZE identity {{cr.dsout}}.L {{cr.work_qf}}.H {{cr.mask_row}} LR0 ;;
    LD.MASK LR0 {{cr.mask_row}} ;;
{% endif %}
batch:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR13 {{cr.out0_d1}} ;;
head:
    SET LR4 LR2 ; SET LR11 LR15 ;;
row:
    SET LR6 LR5 ; SET LR7 CR0 ;;
{% if n > 128 %}
    INC LR7 {{(n-1)//128}} ;;
{% endif %}
{% if k == 64 %}
    BEQ LR3 CR0 aligned ;;
    LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 ;;
    {{ tiles('odd', true) }}
    B row_done ;;
aligned:
{% endif %}
    LD.MULT R0 LR4 {{cr.in0}} ;;
    {{ tiles('even', false) }}
{% if k == 64 %}
row_done:
{% endif %}
    ADD LR4 LR4 {{cr.arows}} ; DEC LR11 1 ; BNE LR11 CR1 row ;;
    ADD LR5 LR5 {{cr.bstep}} ; DEC LR14 1 ; BEQ LR14 CR1 done ;;
    DEC LR13 1 ; BEQ LR13 CR1 next_batch ;;
    {% if k < 128 %}
    INC LR3 {{k}} ;;
    BLT.S LR3 {{cr.dotds}}.H head ;;
    SET LR3 CR0 ; INC LR2 1 ; B head ;;
    {% else %}
    INC LR2 1 ; B head ;;
    {% endif %}
next_batch:
    ADD LR1 LR1 {{cr.agap}} ; B batch ;;
done:
    HALT ;;
