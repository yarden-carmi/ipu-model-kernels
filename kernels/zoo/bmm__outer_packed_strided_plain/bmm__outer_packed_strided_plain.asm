{% set phases = 2 if ((in0_d2+63)//64)%2 else 1 %}
{% set phasek = k//phases %}
{% set astride = 2*((in0_d2+63)//64) %}
{% set step = 16 if phasek % 16 == 0 else 15 if phasek % 15 == 0 else 12 if phasek % 12 == 0 else 6 %}
{% set chunks = k // step %}
{% set tiles = (n + 127) // 128 %}
{% set tail = (n - 1) % 128 + 1 %}
{% set full = cr.ds ~ '.L' %}
{% set aq = cr.qf_in0 ~ '.L' %}
{% set bq = cr.qf_in1 ~ '.L' %}
{% set sq = aq %}
{% set bs = (in1_d1+31)//32 %}
{% macro seti(r, x) %}
{% if x > 255 %}
{{ seti(r, x//4) }} ;;
ADD {{ r }} {{ r }} {{ r }} ;;
ADD {{ r }} {{ r }} {{ r }}{% if x%4 %} ;; INC {{ r }} {{ x%4 }}{% endif %}
{% else %}SET {{ r }} CR0{% if x %} ;; INC {{ r }} {{ x }}{% endif %}{% endif %}
{% endmacro %}

# Gather two adjacent stored positions (eight batch/position scalars) at
# each K tap. A panel row has eight 16-lane scalar streams.
    {{ seti('LR15', in0_d1) }} ; SET LR14 CR0 ;;
    SET LR13 CR0 ; {{ seti('LR11',128) }} ;;
    {{ seti('LR12',k*2*((in0_d2+63)//64)) }} ;;
    {% if phases==2 %}{{ seti('LR4',chunks//2) }} ;;{% endif %}
    SET LR5 CR0 ;;
a_plane:
    {{ seti('LR10', (m+1)//2) }} ; SET LR9 LR13 ;;
a_first_group:
    SET LR0 {{ cr.source }} ; SET LR1 {{ cr.source }} ;;
    ADDBI LRD0 4 ;;
    SET LR0 {{ cr.source }} ;;
    SET LR8 CR0 ;;
a_group:
    {{ seti('LR6', chunks) }} ; SET LR7 LR9 ;;
a_chunk:
    SET LR2 {{ cr.destlo }} ; SET LR3 {{ cr.desthi }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% for i in range(step) %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ aq }} ; ACC.RESHAPE LRD0 LRD2 0
    {% if not loop.first %}; ADDBI LRD2 1{% endif %}
    {% if not loop.last %}; LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR7 {{ astride*phases }}
    {% else %}; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.apanel }} LR14 ; INC LR7 {{ astride*phases }} ; DEC LR6 1{% endif %} ;;
{% endfor %}
    {% if phases==2 %}
    BNE LR6 LR4 a_continue ;;
    SET LR7 LR9 ;;
    INC LR7 {{ astride }} ;;
a_continue:
    {% endif %}
    INC LR14 1 ; BNE LR6 CR0 a_chunk ;;
    INC LR8 8 ; ADDBI LRD0 8 ; DEC LR10 1 ; BEQ LR10 CR1 a_next_plane ;;
    BNE LR8 LR11 a_group ;;
    INC LR9 1 ; B a_first_group ;;
a_next_plane:
    ADD LR13 LR13 LR12 ; DEC LR15 1 ; BNE LR15 CR1 a_plane ;;

{% macro bfirst(pair, count) %}
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    {% if count > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.STRIDE 16 on off LR0 ; LD.MULT R1 LR10 {{ cr.in1 }} ; INC LR10 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.STRIDE 16 on off LR2 ; ACTIVATE.QUANTIZE identity {{ full }} {{ bq }} {{ cr.tmp }} {{ 'LR2' if pair else 'LR0' }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.STRIDE 16 on_inv off LR0 ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.STRIDE 16 on_inv off LR2 ; ACTIVATE.QUANTIZE identity {{ full }} {{ bq }} {{ cr.tmp }} {{ 'LR3' if pair else 'LR4' }} ;;
    {% else %}
    {% for parity in ['on','on_inv'] %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.STRIDE 16 {{ parity }} off LR0 ; ACTIVATE.QUANTIZE identity {{ cr.half_panel }}.L {{ bq }} {{ cr.tmp }} {{ ('LR2' if loop.first else 'LR3') if pair else ('LR0' if loop.first else 'LR4') }} ;;
    {% endfor %}
    {% endif %}
{% endmacro %}

{% macro packb(width, label) %}
    ADD LR10 LR15 LR14 ; {{ seti('LR5', k) }} ;;
    SET LR11 CR0 ; SET LR4 CR1 ;;
    DEC LR11 1 ;;
    {{ seti('LR1',128) }} ;;
    {{ seti('LR2',2) }} ;;
    {{ seti('LR3',3) }} ;;
    {% if phases==2 %}{{ seti('LR6',phasek+1) }} ;;{% endif %}
{{ label }}:
    {{ bfirst(0, (width+31)//32) }}
    {% if width > 64 %}
    INC LR10 1 ;;
    {{ bfirst(1, (width-64+31)//32) }}
    DEC LR10 {{ 2 if width>96 else 1 }} ;;
    {% endif %}
    {% if width>32 %}DEC LR10 1 ;;{% endif %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {% for batch in range(4) %}
    {% set mode = 'on' if batch<2 else 'on_inv' %}
    {% set reg = 'LR1' if batch%2 else 'LR0' %}
    MULT.VE {{ reg }} CR1 0 LR0 {{ full }} {{ bq }} ; ACC.STRIDE 16 {{ mode }} off LR0
    {% if width <= 64 %}; ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ sq }} {{ cr.bpanel }} LR11 ; INC LR11 1{% endif %}
    {% if batch==0 %}; LD.MULT R1 LR4 {{ cr.tmp }}{% endif %} ;;
    {% if width > 64 %}
    LD.MULT.CYCLIC {{ 'LR3' if batch%2 else 'LR2' }} {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.STRIDE 16 {{ mode }} off LR2 ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.bpanel }} LR11 ; INC LR11 1 ;;
    {% endif %}
    {% endfor %}
    {% if phases==2 %}
    INC LR10 {{ bs }} ; BEQ LR5 LR6 {{ label }}_odd ;;
    {% endif %}
    INC LR10 {{ bs }} ; DEC LR5 1 ; BNE LR5 CR1 {{ label }} ;;
    {% if phases==2 %}
    B {{ label }}_done ;;
{{ label }}_odd:
    ADD LR10 LR15 LR14 ; DEC LR5 1 ;;
    INC LR10 {{ bs }} ; B {{ label }} ;;
{{ label }}_done:
    SET LR0 CR0 ;;
    {% endif %}
{% endmacro %}

{% macro dot(first, final) %}
    {% if first %}
    LD.MULT R0 LR2 {{ cr.apanel }} {% if chunks>2 %}; INC LR4 {{ chunks-2 }}{% endif %} ;;
    {% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.bpanel }} LR0 ; SET LR3 LR11 ;;
    {% for i in range(step) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ sq }} ; ACC.ADD{% if first and loop.first %}.FIRST{% endif %} ; INC LR3 1 ; INC LR1 4
    {% if not loop.last %}; LD.MULT.CYCLIC LR1 {{ cr.bpanel }} LR0
    {% else %}; INC LR2 1{% if not final %} ; LD.MULT R0 LR2 {{ cr.apanel }}{% endif %}
    {% if not final and not first %} ; BNE LR2 LR4 chunk{% endif %}
    {% endif %} ;;
    {% endfor %}
{% endmacro %}

    SET LR15 CR0 ; SET LR13 CR0 ; SET LR12 CR0 ;;
    SET LR9 CR0 ; SET LR0 CR0 ;;
    {% set bhead = k*((in1_d1+31)//32) %}
    {{ seti('LR15', in0_d1*bhead) }} ;;
head:
    SET LR14 CR0 ;;
tile:
    {% if tiles>1 and tail<128 %}
    {{ seti('LR5', (tiles-1)*4) }} ;;
    BLT.S LR14 LR5 full_pack ;;
    {{ packb(tail,'b_tail') }}
    B compute ;;
full_pack:
    {% endif %}
    {{ packb(128 if tiles>1 else tail,'b_full') }}
compute:
    SET LR8 CR0 ; SET LR11 LR12 ; SET LR5 LR13 ;;
    DEC LR11 1 ;;
    {% if tiles>1 %}
    SET LR6 CR0 ; SET LR7 LR14 ; BEQ LR14 CR0 tile_offset_done ;;
tile_offset:
    DEC LR7 4 ; INC LR6 1 ;;
    BNE LR7 CR0 tile_offset ;;
tile_offset_done:
    ADD LR5 LR5 LR6 ;;
    {% endif %}
batch:
    SET LR2 LR9 ; {{ seti('LR6',m) }} ;;
row:
    SET LR1 LR8 ; SET LR4 LR2 ;;
    {{ dot(true, chunks==1) }}
    {% if chunks>2 %}
chunk:
    {{ dot(false, false) }}
    {% endif %}
    {% if chunks>1 %}
    {{ dot(false, true) }}
    {% endif %}
    {% if tiles>1 and tail<128 %}
    {{ seti('LR7',(tiles-1)*4) }} ;;
    BNE LR14 LR7 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B stored ;;
store_full:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ 'L' if tiles>1 else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
stored:
    INC LR5 {{ tiles }} ; INC LR2 {{ chunks }} ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    {{ seti('LR7',3) }} ;;
    INC LR8 1 ; INC LR11 16 ; BNE LR8 LR7 next_batch ;;
    {{ seti('LR7',(tiles-1)*4) }} ;;
    BNE LR14 LR7 next_tile ;;
    {{ seti('LR7',m*tiles) }} ;;
    ADD LR13 LR13 LR7 ;;
    B head_next ;;
next_batch:
    {{ seti('LR7',(in0_d1-1)*m*tiles) }} ;;
    ADD LR5 LR5 LR7 ; B batch ;;
next_tile:
    INC LR14 4 ; B tile ;;
head_next:
    {{ seti('LR7',in0_d1*m*tiles) }} ;;
    BEQ LR13 LR7 done ;;
    {{ seti('LR7',bhead) }} ;;
    ADD LR15 LR15 LR7 ;;
    BEQ LR12 CR0 head_odd ;;
    SET LR12 CR0 ; INC LR9 {{ chunks }} ; B head ;;
head_odd:
    INC LR12 64 ; B head ;;
done:
    HALT ;;
