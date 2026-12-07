{% set h = in0_d1 %}
{# Repack four row-aligned column quarters into one scratch row per 32
   consecutive elements of the first quarter. Process one chunk at a time. #}
{% macro split(s,q) %}
    SET LR4 {{ cr.bytes_lo }} ; SET LR5 {{ cr.bytes_hi }} ;;
    SET LR6 {{ cr.bytes_lo }} ; SET LR7 {{ cr.bytes_hi }} ; LD.MULT R0 LR{{ [2,3,9,11][q] }} {{ cr.in0 }} ;;
    ADDBI LRD4 {{ s*32 }} ; ADDBI LRD6 {{ q*32 }} ;;
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} {% if i==3 and q==3 %}; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tile }} LR8{% endif %} ;;
{% endfor %}
{% endmacro %}

{# For token residues 4*p through 4*p+3, the scratch row deltas repeat
   every eight columns because H is divisible by four. #}
{% macro phase(p) %}
phase{{ p }}:
    SET LR15 CR0 ; SET LR7 {{ cr.spaced_dst }} ; SET LR3 LR2 ;;
    SET LR5 {{ cr.spaced_dst }} ;;
    ADDB LRD4 LR9 ;;
    ADDBI LRD4 {{ 4*p }} ;;
cols{{ p }}:
    LD.MULT R0 LR3 {{ cr.tile }} ;;
{% for j in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 4 {% if j %}; ADDBI LRD4 {{ (j*h+4*p)%32-((j-1)*h+4*p)%32 }} ; ADDBI LRD6 1{% endif %}; INC LR3 {{ ((j+1)*h+4*p)//32-(j*h+4*p)//32 }} {% if j<7 %}; LD.MULT R0 LR3 {{ cr.tile }}{% endif %} ;;
{% endfor %}
    INC LR15 1 ; ADDBI LRD6 1 ; ADDBI LRD4 {{ 4*p-(7*h+4*p)%32 }} ; BLT.S LR15 {{ cr.bounds }}.H cols{{ p }} ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    ADD LR11 LR11 {{ cr.adjust }}.L ; ADD LR13 LR13 {{ cr.adjust }}.L ; INC LR9 1 ; BLT.S LR9 {{ cr.bounds }}.H phase{{ p }} ;;
    SET LR9 CR0 ; INC LR1 4 ;;
    BGE.S LR1 {{ cr.bounds }}.L finish_chunk ;;
{% endmacro %}

chunks:
{% for s in range(4) %}
    SET LR2 LR12 ; SET LR1 {{ cr.quarter }}.L ; SET LR8 CR0 ;;
    INC LR8 {{ s }} ; DEC LR1 1 ; ADD LR3 LR12 {{ cr.quarter }}.L ;;
    ADD LR9 LR3 {{ cr.quarter }}.L ;;
    ADD LR11 LR9 {{ cr.quarter }}.L ;;
pack_row{{ s }}:
{% for q in range(4) %}
    {{ split(s,q) }}
{% endfor %}
    INC LR2 1 ; INC LR3 1 ; INC LR9 1 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    INC LR8 4 ; INC LR11 1 ; DEC LR1 1 ;;
    BGE.S LR1 CR0 pack_row{{ s }} ;;
{% endfor %}

    SET LR11 LR14 ; SET LR13 LR10 ; SET LR1 CR0 ;;
    SET LR2 CR0 ; SET LR9 CR0 ; SET LR8 CR0 ;;
groups32:
    NOP ;;
{% for p in range(8) %}
    {{ phase(p) }}
{% endfor %}
    INC LR2 1 ; B groups32 ;;
finish_chunk:
{% if out0_d1%256 %}
    SET LR3 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ 255-out0_d1%256 }} ;;
pad:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    ADD LR13 LR13 {{ cr.adjust }}.L ; INC LR3 1 ; BLT.S LR3 LR15 pad ;;
{% endif %}
    ADD LR12 LR12 {{ cr.quarter }}.H ; INC LR14 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.adjust }}.H chunks ;;
    HALT ;;
